import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/posts/posts_screen.dart';
import 'package:postdee_mobile/features/posts/post_detail_screen.dart';
import 'package:postdee_mobile/features/templates/templates_screen.dart';

Widget _app(Widget screen, String code,
        {double scale = 1, bool dark = false}) =>
    MaterialApp(
      locale: Locale(code),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate
      ],
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: screen,
    );

void main() {
  for (final code in ['vi', 'tl']) {
    for (final dark in [false, true]) {
      testWidgets(
          '$code posts and templates fit 320dp at 2x text in ${dark ? 'dark' : 'light'} mode',
          (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 780);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        AppTheme.applyThemeMode(dark ? ThemeMode.dark : ThemeMode.light);
        addTearDown(() => AppTheme.applyThemeMode(ThemeMode.light));
        await tester.pumpWidget(_app(
            PostsScreen(loadPosts: () async => []), code,
            scale: 2, dark: dark));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(_app(
            Scaffold(body: TemplatesScreen(loadTemplates: () async => [])),
            code,
            scale: 2,
            dark: dark));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final (code, heading, search) in [
    ('vi', 'Tất cả bài đăng', 'Tìm chú thích hoặc mã bài đăng'),
    ('tl', 'Lahat ng post', 'Hanapin ang caption o post ID'),
  ]) {
    testWidgets(
        '$code post list localizes controls and preserves authored captions',
        (tester) async {
      await tester.pumpWidget(_app(
          PostsScreen(
              loadPosts: () async => [
                    PostSummaryResult(
                        id: 'owner-post',
                        caption: 'Home ร้านของฉัน',
                        videoS3Key: '',
                        platforms: const ['TIKTOK'],
                        status: 'PUBLISHED',
                        createdAt: DateTime(2026, 11, 13)),
                  ]),
          code));
      await tester.pumpAndSettle();
      expect(find.text(heading), findsOneWidget);
      expect(find.text(search), findsOneWidget);
      expect(find.text('Home ร้านของฉัน'), findsOneWidget);
      expect(find.text('All posts'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'template language switches preserve saved and unsaved customer text',
      (tester) async {
    final screen = Scaffold(
        body: TemplatesScreen(
      key: const ValueKey('stable-templates'),
      loadTemplates: () async => [
        TextTemplateResult(
            id: 'saved',
            title: 'Home',
            body: 'Notifications ร้านของฉัน',
            createdAt: DateTime(2026, 11, 13))
      ],
    ));
    await tester.pumpWidget(_app(screen, 'vi'));
    await tester.pumpAndSettle();
    expect(find.text('Mẫu'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'Home chưa lưu');
    await tester.enterText(
        find.byType(TextField).at(1), 'Notifications hindi pa saved');
    await tester.pumpWidget(_app(screen, 'tl'));
    await tester.pumpAndSettle();
    expect(find.text('Mga template'), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Notifications ร้านของฉัน'), findsOneWidget);
    expect(find.text('Home chưa lưu'), findsOneWidget);
    expect(find.text('Notifications hindi pa saved'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (code, reason) in [
    (
      'vi',
      'Gói trả phí đã hết hạn trước giờ đăng, nên bài đăng này chưa được gửi. Gia hạn Starter hoặc Pro rồi tạo bài đăng mới.'
    ),
    (
      'tl',
      'Nag-expire ang bayad mong plan bago ang oras ng pag-post, kaya hindi naipadala ang post na ito. I-renew ang Starter o Pro at gumawa ng bagong post.'
    ),
  ]) {
    testWidgets(
        '$code keeps paid-plan failures distinct from channel connection problems',
        (tester) async {
      await tester.pumpWidget(_app(
          PostDetailScreen(
            refreshOnOpen: false,
            post: PostSummaryResult(
                id: 'paid-post',
                caption: 'User caption',
                videoS3Key: '',
                platforms: const ['TIKTOK'],
                status: 'FAILED',
                createdAt: DateTime(2026, 11, 13),
                platformResults: const [
                  PostPlatformResult(
                      postId: 'paid-post',
                      platform: 'TIKTOK',
                      status: 'FAILED',
                      errorMessage: 'PAID_PLAN_REQUIRED')
                ]),
          ),
          code));
      await tester.pumpAndSettle();
      expect(find.textContaining(reason), findsOneWidget);
      expect(find.byKey(const ValueKey('post-detail-review-TIKTOK')),
          findsNothing);
      expect(find.text('User caption'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
