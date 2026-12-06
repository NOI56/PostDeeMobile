import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/app.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/core/theme/theme_controller.dart';
import 'package:postdee_mobile/features/shell/postdee_shell.dart';
import 'package:postdee_mobile/features/uploader/video_picker_service.dart';

import 'support/line_break_expectations.dart';
import 'support/publish_preflight_fixtures.dart';
import 'support/test_publish_draft_store.dart';
import 'support/uploader_wizard_test_navigation.dart';

Finder _referenceNav() =>
    find.byKey(const ValueKey('postdee-reference-bottom-nav'));

Finder _referenceNavButton(String label) => find.descendant(
      of: _referenceNav(),
      matching: find.bySemanticsLabel(label),
    );

Future<void> _tapReferenceNavButton(
  WidgetTester tester,
  String label,
) async {
  await tester.tap(_referenceNavButton(label));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('configures supported app locales', (tester) async {
    final sessionStore = PostDeeAuthSessionStore.instance;
    sessionStore.clear();
    addTearDown(sessionStore.clear);

    await tester.pumpWidget(const PostDeeApp());

    final materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(materialApp.locale, const Locale('th'));
    expect(materialApp.supportedLocales, PostDeeLocalizations.supportedLocales);
    expect(
      materialApp.localizationsDelegates,
      contains(PostDeeLocalizations.delegate),
    );
  });

  testWidgets('uses English shell labels when device locale is English',
      (tester) async {
    final sessionStore = PostDeeAuthSessionStore.instance;
    sessionStore.signIn(
      const AuthSession(
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
        displayName: 'PostDee Seller',
      ),
    );
    addTearDown(sessionStore.clear);

    await tester.pumpWidget(const PostDeeApp(locale: Locale('en')));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Notifications'), findsOneWidget);
    expect(find.byType(BottomNavigationBar), findsNothing);
    expect(_referenceNav(), findsOneWidget);
    for (final label in [
      'Home',
      'Calendar',
      'Create post',
      'Store link',
      'Account'
    ]) {
      expect(_referenceNavButton(label), findsOneWidget);
    }
  });
  testWidgets('uses English login labels when app locale is English',
      (tester) async {
    final sessionStore = PostDeeAuthSessionStore.instance;
    sessionStore.clear();
    addTearDown(sessionStore.clear);

    await tester.pumpWidget(const PostDeeApp(locale: Locale('en')));

    expect(find.text('Post once. Sell everywhere.'), findsOneWidget);
    expect(
      find.text(
          'Post one video to TikTok, Shorts,\nReels and Facebook at once.'),
      findsOneWidget,
    );
    expect(
      find.text('One account works on the web and in the mobile app.'),
      findsOneWidget,
    );
    expect(find.text('Sign in with Google'), findsOneWidget);
    expect(
      find.text('Sign-in is not available right now. Please try again later.'),
      findsOneWidget,
    );
    expect(find.byType(BottomNavigationBar), findsNothing);
  });

  testWidgets('uses English home labels when app locale is English',
      (tester) async {
    final sessionStore = PostDeeAuthSessionStore.instance;
    sessionStore.signIn(
      const AuthSession(
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
        displayName: 'PostDee Seller',
      ),
    );
    addTearDown(sessionStore.clear);

    await tester.pumpWidget(const PostDeeApp(locale: Locale('en')));
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsWidgets);
    expect(find.text('Could not check plan'), findsOneWidget);
    expect(find.text('Basic plan'), findsNothing);
    expect(find.text('AI editing'), findsNothing);
    expect(find.text('Views this month'), findsNothing);
    expect(find.text('Likes this month'), findsNothing);
    expect(find.text('Create a new post'), findsNothing);
    // The Home shortcut and the bottom-nav tab share one name.
    expect(find.text('Profile link'), findsNothing);
    expect(find.text('Store link'), findsNWidgets(2));
    expect(find.text('Latest posts'), findsOneWidget);
    expect(find.text('View all'), findsNothing);
    expect(find.text('Pro plan'), findsNothing);
    expect(find.text('23 days left'), findsNothing);
    expect(find.text('+12% from last week'), findsNothing);
    expect(find.text('Posted today 2'), findsNothing);
    expect(find.text('Published'), findsNothing);
    expect(find.text('Processing'), findsNothing);
    expect(find.text('Waiting to send'), findsNothing);
    expect(
      find.byKey(const ValueKey('home-latest-posts-empty')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('home-latest-posts-error')),
      findsOneWidget,
    );

    await tester.drag(find.byType(Scrollable).first, const Offset(0, -700));
    await tester.pumpAndSettle();

    expect(find.text('Shortcuts'), findsNothing);
    expect(find.widgetWithText(TextButton, 'Upload'), findsNothing);
    expect(find.widgetWithText(TextButton, 'Templates'), findsNothing);
  });
  testWidgets('keeps home shortcuts hidden on a phone viewport',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final sessionStore = PostDeeAuthSessionStore.instance;
    sessionStore.signIn(
      const AuthSession(
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
        displayName: 'PostDee Seller',
      ),
    );
    addTearDown(sessionStore.clear);

    await tester.pumpWidget(const PostDeeApp(locale: Locale('th')));
    await tester.pumpAndSettle();

    final shortcutsTitle = find.text('ทางลัด');
    final uploadShortcut = find.widgetWithText(TextButton, 'อัปโหลด');
    final templatesShortcut = find.widgetWithText(TextButton, 'เทมเพลต');

    expect(shortcutsTitle, findsNothing);
    expect(uploadShortcut, findsNothing);
    expect(templatesShortcut, findsNothing);
  });

  testWidgets('keeps home shell chrome compact on a phone viewport',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final sessionStore = PostDeeAuthSessionStore.instance;
    sessionStore.signIn(
      const AuthSession(
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
        displayName: 'PostDee Seller',
      ),
    );
    addTearDown(sessionStore.clear);

    await tester.pumpWidget(const PostDeeApp(locale: Locale('th')));
    await tester.pumpAndSettle();

    expect(find.byType(AppBar), findsNothing);
    final surfaceRect = tester.getRect(
      find.byKey(const ValueKey('postdee-nav-surface')),
    );
    final viewportSize =
        tester.view.physicalSize / tester.view.devicePixelRatio;
    // One hairline past the left, right and bottom edges: the surface covers
    // the whole width and the bottom inset, and only its top line shows.
    expect(surfaceRect.left, -1);
    expect(surfaceRect.right, viewportSize.width + 1);
    expect(surfaceRect.bottom, viewportSize.height + 1);
    expect(tester.getSize(_referenceNav()).height, lessThanOrEqualTo(92));
  });
  testWidgets(
      'keeps wizard schedule controls above its footer on a phone viewport',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final sessionStore = PostDeeAuthSessionStore.instance;
    sessionStore.signIn(
      const AuthSession(
        userId: 'layout-pro-user',
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
        displayName: 'PostDee Seller',
      ),
    );
    addTearDown(sessionStore.clear);

    // The layout exercise needs a known scheduling entitlement. Use the
    // existing shell injection rather than assuming the offline API is Pro.
    final videoDirectory =
        Directory.systemTemp.createTempSync('postdee-app-wizard-');
    final video = File('${videoDirectory.path}/layout.mp4')
      ..writeAsBytesSync([1, 2, 3]);
    addTearDown(() {
      if (video.existsSync()) video.deleteSync();
      if (videoDirectory.existsSync()) videoDirectory.deleteSync();
    });
    var remoteWrites = 0;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: PostDeeThemeController.instance.themeMode,
      locale: const Locale('th'),
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: PostDeeLocalizations.supportedLocales,
      home: PostDeeShell(
        languageController: PostDeeLanguageController.instance,
        uploaderDraftStore:
            TestPublishDraftStore(ownerUserId: 'layout-pro-user'),
        pickVideo: () async => PickedVideoFile(
            name: 'layout.mp4',
            path: video.path,
            sizeBytes: 3,
            width: 1080,
            height: 1920,
            durationSeconds: 10),
        probePublishMedia: probeValidPublishMedia,
        loadSocialConnections: () async => const [
          SocialConnectionResult(
              platform: 'TIKTOK',
              connected: true,
              externalAccountId: 'layout-tiktok',
              displayName: 'Layout seller')
        ],
        loadSocialPublishingReadiness: connectedPublishingReadinessForTests,
        createUpload: (_) async {
          remoteWrites++;
          throw StateError('Layout navigation must not upload');
        },
        createPost: (_) async {
          remoteWrites++;
          throw StateError('Layout navigation must not publish');
        },
        loadSubscription: () async => const SubscriptionStatusResult(
          userId: 'layout-pro-user',
          plan: 'PRO',
          status: 'ACTIVE',
          canSchedule: true,
          canUseAiCaptions: true,
          canUseAnalytics: true,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await _tapReferenceNavButton(tester, 'สร้างโพสต์');

    expect(_referenceNav(), findsNothing);
    // A new post opens on the channels step; the clip is picked on the next.
    await goToUploaderStep(tester, 0);
    final picker = find.byKey(const ValueKey('uploader-video-preview-picker'));
    await tester.scrollUntilVisible(picker, 180,
        scrollable: uploaderMainScroll);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 1);
    await tester.enterText(find.byKey(const ValueKey('uploader-caption-field')),
        'ข้อความสำหรับตรวจตำแหน่งการตั้งเวลา');
    await goToUploaderStep(tester, 2);
    final channel = find.byKey(const ValueKey('uploader-platform-TIKTOK'));
    await tester.scrollUntilVisible(channel, 180,
        scrollable: uploaderMainScroll);
    await tester.ensureVisible(channel);
    await tester.pumpAndSettle();
    await tester.tap(channel);
    await tester.pumpAndSettle();
    await goToUploaderStep(tester, 3);
    final footerTop = tester
        .getTopLeft(
          find.byKey(const ValueKey('uploader-sticky-action-bar')),
        )
        .dy;
    final schedulePanel = find.byKey(
      const ValueKey('uploader-schedule-panel'),
    );
    final postNowButton = find.byKey(
      const ValueKey('uploader-schedule-now'),
    );
    final scheduleButton = find.byKey(
      const ValueKey('uploader-schedule-later'),
    );
    final scheduleAtField = find.byKey(
      const ValueKey('uploader-schedule-at-field'),
    );

    await tester.scrollUntilVisible(
      schedulePanel,
      500,
      scrollable: uploaderMainScroll,
    );
    await tester.pumpAndSettle();

    expect(schedulePanel, findsOneWidget);
    expect(postNowButton, findsOneWidget);
    expect(scheduleButton, findsOneWidget);
    expect(scheduleAtField, findsNothing);
    expect(
        tester.getBottomLeft(schedulePanel).dy, lessThanOrEqualTo(footerTop));
    expect(tester.getBottomLeft(postNowButton).dy, lessThan(footerTop));
    expect(tester.getBottomLeft(scheduleButton).dy, lessThan(footerTop));

    await tester.tap(scheduleButton);
    await tester.pumpAndSettle();

    expect(scheduleAtField, findsNothing);
    expect(
      find.byKey(const ValueKey('uploader-schedule-day-tomorrow')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('uploader-schedule-time-1830')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('uploader-schedule-summary')),
      findsOneWidget,
    );
    expect(remoteWrites, 0);
  });

  testWidgets('keeps upload video preview compact on a phone viewport',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final sessionStore = PostDeeAuthSessionStore.instance;
    sessionStore.signIn(
      const AuthSession(
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
        displayName: 'PostDee Seller',
      ),
    );
    addTearDown(sessionStore.clear);

    await tester.pumpWidget(const PostDeeApp(locale: Locale('th')));
    await tester.pumpAndSettle();

    await _tapReferenceNavButton(tester, 'สร้างโพสต์');
    // The clip step follows the channels step the post opens on.
    await goToUploaderStep(tester, 0);

    final videoPreview = find.byKey(
      const ValueKey('uploader-video-preview-picker'),
    );

    expect(videoPreview, findsOneWidget);
    final viewportWidth =
        tester.view.physicalSize.width / tester.view.devicePixelRatio;
    final footerTop = tester
        .getTopLeft(
          find.byKey(const ValueKey('uploader-sticky-action-bar')),
        )
        .dy;
    expect(_referenceNav(), findsNothing);
    expect(tester.getSize(videoPreview).width, lessThan(viewportWidth / 2));
    expect(tester.getBottomLeft(videoPreview).dy, lessThan(footerTop));
  });

  testWidgets('keeps wizard actions sticky inside the phone viewport',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final sessionStore = PostDeeAuthSessionStore.instance;
    sessionStore.signIn(
      const AuthSession(
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
        displayName: 'PostDee Seller',
      ),
    );
    addTearDown(sessionStore.clear);

    await tester.pumpWidget(const PostDeeApp(locale: Locale('th')));
    await tester.pumpAndSettle();

    await _tapReferenceNavButton(tester, 'สร้างโพสต์');

    expect(_referenceNav(), findsNothing);
    final viewportBottom =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    final stickyPostButton = find.byKey(
      const ValueKey('uploader-sticky-post-button'),
    );
    final stickyActionBar = find.byKey(
      const ValueKey('uploader-sticky-action-bar'),
    );

    expect(stickyActionBar, findsOneWidget);
    expect(stickyPostButton, findsOneWidget);
    expect(tester.getTopLeft(stickyActionBar).dy, greaterThan(0));
    expect(
      tester.getTopLeft(stickyActionBar).dy,
      lessThan(tester.getTopLeft(stickyPostButton).dy),
    );
    expect(tester.getTopLeft(stickyPostButton).dy, greaterThan(0));
    expect(tester.getBottomLeft(stickyPostButton).dy, lessThan(viewportBottom));
    final nextAction = find.byKey(const ValueKey('uploader-wizard-next'));
    expect(tester.widget<FilledButton>(nextAction).onPressed, isNotNull);
  });

  for (final themeMode in const [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('uses green selected nav colors in ${themeMode.name} mode',
        (tester) async {
      final initialThemeMode =
          AppTheme.isLightMode ? ThemeMode.light : ThemeMode.dark;
      final themeController = PostDeeThemeController(initialMode: themeMode);
      final sessionStore = PostDeeAuthSessionStore.instance;
      sessionStore.signIn(
        const AuthSession(
          idToken: 'firebase-id-token',
          email: 'seller@example.com',
          displayName: 'PostDee Seller',
        ),
      );
      addTearDown(() {
        sessionStore.clear();
        themeController.dispose();
        AppTheme.applyThemeMode(initialThemeMode);
      });

      await tester.pumpWidget(
        PostDeeApp(
            locale: const Locale('th'), themeController: themeController),
      );
      await tester.pumpAndSettle();

      final systemIcons =
          themeMode == ThemeMode.light ? Brightness.dark : Brightness.light;
      expect(SystemChrome.latestStyle?.systemNavigationBarIconBrightness,
          systemIcons);
      expect(SystemChrome.latestStyle?.statusBarIconBrightness, systemIcons);

      final surface = tester.widget<Material>(
        find.byKey(const ValueKey('postdee-nav-surface')),
      );
      expect(surface.color, AppTheme.navSurface);
      expect(surface.color!.a, 1);
      expect(surface.elevation, 0);
      final surfaceShape = surface.shape! as RoundedRectangleBorder;
      expect(surfaceShape.side.color, AppTheme.border,
          reason: 'The nav keeps a top hairline in the active theme.');
      expect(surfaceShape.side.width, 1);
      expect(
        find.descendant(
          of: _referenceNav(),
          matching: find.byType(BackdropFilter),
        ),
        findsNothing,
      );
      expect(find.byType(BottomNavigationBar), findsNothing);

      void expectMenuColors(String label, IconData icon,
          {required bool selected}) {
        final button = _referenceNavButton(label);
        final expectedColor =
            selected ? AppTheme.navActive : AppTheme.textSecondary;
        expect(
          tester
              .widget<Icon>(
                find.descendant(of: button, matching: find.byIcon(icon)),
              )
              .color,
          expectedColor,
        );
        expect(
          tester
              .widget<Text>(
                find.descendant(of: button, matching: find.text(label)),
              )
              .style!
              .color,
          expectedColor,
        );
        expect(tester.widget<Semantics>(button).properties.selected, selected);
        final indicator = find.descendant(
          of: _referenceNav(),
          matching:
              find.byKey(const ValueKey('postdee-nav-selected-indicator')),
        );
        expect(indicator, findsOneWidget);
        final decoration =
            tester.widget<DecoratedBox>(indicator).decoration as BoxDecoration;
        expect(decoration.color, AppTheme.navActive);
        expect(tester.getSize(indicator), const Size(4, 4));
        final buttonX = tester.getCenter(button).dx;
        final indicatorX = tester.getCenter(indicator).dx;
        if (selected) {
          expect(indicatorX, closeTo(buttonX, 0.1));
        } else {
          expect((indicatorX - buttonX).abs(), greaterThan(1));
        }
      }

      expectMenuColors('หน้าหลัก', Icons.home_outlined, selected: true);
      expectMenuColors('ปฏิทิน', Icons.calendar_today_outlined,
          selected: false);
      expectMenuColors('ลิงก์ร้าน', Icons.link_outlined, selected: false);
      expectMenuColors('บัญชี', Icons.person_outline_rounded, selected: false);
      await _tapReferenceNavButton(tester, 'ปฏิทิน');
      expectMenuColors('หน้าหลัก', Icons.home_outlined, selected: false);
      expectMenuColors('ปฏิทิน', Icons.calendar_today_outlined, selected: true);
      await _tapReferenceNavButton(tester, 'ลิงก์ร้าน');
      expectMenuColors('ลิงก์ร้าน', Icons.link_outlined, selected: true);
      expectMenuColors('ปฏิทิน', Icons.calendar_today_outlined,
          selected: false);
      await _tapReferenceNavButton(tester, 'บัญชี');
      expectMenuColors('บัญชี', Icons.person_outline_rounded, selected: true);
      expectMenuColors('ลิงก์ร้าน', Icons.link_outlined, selected: false);
      await _tapReferenceNavButton(tester, 'หน้าหลัก');
      expectMenuColors('หน้าหลัก', Icons.home_outlined, selected: true);
      expectMenuColors('บัญชี', Icons.person_outline_rounded, selected: false);
      expect(
        tester
            .widget<Icon>(find.descendant(
              of: _referenceNavButton('สร้างโพสต์'),
              matching: find.byIcon(Icons.add_rounded),
            ))
            .color,
        Colors.white,
      );
      expect(
        find.descendant(of: _referenceNav(), matching: find.text('สร้างโพสต์')),
        findsNothing,
      );
    });
  }
  testWidgets('switches between dark and light mode from profile',
      (tester) async {
    final languageController = PostDeeLanguageController(
      initialLocale: const Locale('en'),
    );
    final themeController = PostDeeThemeController();
    final sessionStore = PostDeeAuthSessionStore.instance;
    sessionStore.signIn(
      const AuthSession(
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
        displayName: 'PostDee Seller',
      ),
    );
    addTearDown(() {
      sessionStore.clear();
      languageController.dispose();
      themeController.dispose();
      AppTheme.applyThemeMode(ThemeMode.dark);
    });

    await tester.pumpWidget(
      PostDeeApp(
        languageController: languageController,
        themeController: themeController,
      ),
    );
    await tester.pumpAndSettle();

    expect(themeController.themeMode, ThemeMode.light);
    expect(AppTheme.isLightMode, isTrue);
    final homeLinkShortcut = find.byKey(
      const ValueKey('home-link-in-bio-shortcut'),
      skipOffstage: false,
    );
    expect(homeLinkShortcut, findsOneWidget);
    final lightLinkCardColor = tester.widget<Material>(homeLinkShortcut).color;

    await _tapReferenceNavButton(tester, 'Account');

    final themeRow = find.byKey(const ValueKey('profile-theme-row'));
    await tester.scrollUntilVisible(
      themeRow,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    // The floating capsule nav overlays the bottom of the list; nudge the
    // button above it so the tap doesn't land on the nav.
    final viewportBottom =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    final overlap = tester.getRect(themeRow).bottom -
        (viewportBottom - AppTheme.navOverlap);
    if (overlap > 0) {
      await tester.drag(
        find.byType(Scrollable).first,
        Offset(0, -(overlap + 10)),
      );
      await tester.pumpAndSettle();
    }
    await tester.tap(themeRow);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();

    expect(themeController.themeMode, ThemeMode.dark);
    expect(AppTheme.isLightMode, isFalse);
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark);
    final darkLinkCardColor = tester.widget<Material>(homeLinkShortcut).color;
    expect(darkLinkCardColor, AppTheme.glass);
    expect(darkLinkCardColor, isNot(lightLinkCardColor));

    await tester.tap(themeRow);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();

    expect(themeController.themeMode, ThemeMode.light);
    expect(AppTheme.isLightMode, isTrue);
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.light);
    expect(tester.widget<Material>(homeLinkShortcut).color, lightLinkCardColor);
  });

  testWidgets('switches from English to Thai from the profile language picker',
      (tester) async {
    final languageController = PostDeeLanguageController(
      initialLocale: const Locale('en'),
    );
    final sessionStore = PostDeeAuthSessionStore.instance;
    sessionStore.signIn(
      const AuthSession(
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
        displayName: 'PostDee Seller',
      ),
    );
    addTearDown(sessionStore.clear);

    await tester.pumpWidget(
      PostDeeApp(languageController: languageController),
    );
    await tester.pumpAndSettle();

    expect(_referenceNavButton('Home'), findsOneWidget);

    await _tapReferenceNavButton(tester, 'Account');

    final languageRow = find.byKey(const ValueKey('profile-language-row'));
    await tester.scrollUntilVisible(
      languageRow,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    final viewportBottom =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    final overlap = tester.getRect(languageRow).bottom -
        (viewportBottom - AppTheme.navOverlap);
    if (overlap > 0) {
      await tester.drag(
        find.byType(Scrollable).first,
        Offset(0, -(overlap + 10)),
      );
      await tester.pumpAndSettle();
    }
    await tester.tap(languageRow);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ไทย'));
    await tester.pumpAndSettle();

    expect(languageController.locale, const Locale('th'));
    // The profile route sits on top, so assert its now-Thai content rather than
    // the bottom nav, which is offstage behind the pushed route.
    expect(find.text('ภาษา'), findsOneWidget);
  });

  testWidgets('requires sign-in before showing the main shell', (tester) async {
    final sessionStore = PostDeeAuthSessionStore.instance;
    sessionStore.clear();
    addTearDown(sessionStore.clear);

    await tester.pumpWidget(const PostDeeApp(locale: Locale('th')));

    expect(find.text('เข้าสู่ระบบด้วย Google'), findsOneWidget);
    final googleLogo = tester.widget<Image>(
      find.byKey(const ValueKey('google-sign-in-logo')),
    );
    expect(
      (googleLogo.image as AssetImage).assetName,
      'assets/images/brand/google_g_logo.png',
    );
    expect(find.text('G'), findsNothing);
    expect(findDisplayText('ลงครั้งเดียว ขายได้ทุกที่'), findsOneWidget);
    expect(
      find.text(
          'โพสต์วิดีโอเดียวไป TikTok, Shorts,\nReels และ Facebook พร้อมกัน'),
      findsOneWidget,
    );
    expect(find.text('เข้าสู่ระบบด้วย Google'), findsOneWidget);
    expect(find.text('เข้าสู่ระบบด้วยอีเมล'), findsOneWidget);
    expect(find.byType(BottomNavigationBar), findsNothing);
    expect(find.text('หน้าหลัก'), findsNothing);
  });

  testWidgets('renders PostDee shell with primary screens after sign-in',
      (tester) async {
    final sessionStore = PostDeeAuthSessionStore.instance;
    sessionStore.signIn(
      const AuthSession(
        idToken: 'firebase-id-token',
        email: 'seller@example.com',
        displayName: 'PostDee Seller',
      ),
    );
    addTearDown(sessionStore.clear);

    await tester.pumpWidget(const PostDeeApp(locale: Locale('th')));
    await tester.pumpAndSettle();

    // The Home title and its bottom-nav label share one name.
    expect(find.text('หน้าหลัก'), findsNWidgets(2));
    expect(find.bySemanticsLabel('แจ้งเตือน'), findsOneWidget);
    expect(find.byType(BottomNavigationBar), findsNothing);
    expect(find.text('Google'), findsNothing);
    expect(find.text('เข้าสู่ระบบ Google'), findsNothing);
    expect(_referenceNavButton('หน้าหลัก'), findsOneWidget);
    expect(_referenceNavButton('สร้างโพสต์'), findsOneWidget);
    expect(_referenceNavButton('ปฏิทิน'), findsOneWidget);
    expect(_referenceNavButton('ลิงก์ร้าน'), findsOneWidget);
    expect(_referenceNavButton('บัญชี'), findsOneWidget);
    expect(find.text('เทมเพลต'), findsNothing);

    await _tapReferenceNavButton(tester, 'สร้างโพสต์');

    expect(find.text('สร้างโพสต์ใหม่'), findsOneWidget);
    // A new post opens on its first step, the channels.
    expect(
        find.byKey(const ValueKey('uploader-step-platforms')), findsOneWidget);
    expect(
        find.byKey(const ValueKey('uploader-step-progress')), findsOneWidget);
    expect(_referenceNav(), findsNothing);
    expect(
      find.byKey(const ValueKey('uploader-save-draft-button')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('uploader-close')));
    await tester.pumpAndSettle();
    expect(_referenceNav(), findsOneWidget);
    await _tapReferenceNavButton(tester, 'ปฏิทิน');

    expect(find.text('ประวัติ'), findsNothing);
    expect(find.text('ปฏิทินโพสต์'), findsOneWidget);
    expect(find.text('รีวิวคลิปด้วย AI'), findsNothing);

    await _tapReferenceNavButton(tester, 'ลิงก์ร้าน');

    expect(find.byKey(const ValueKey('link-in-bio-add')), findsOneWidget);
    expect(find.text('ตัดต่อด้วย AI'), findsNothing);
    // The tab's first page is a tab root: a title and no back arrow.
    expect(find.byKey(const ValueKey('link-in-bio-title')), findsOneWidget);
    expect(find.byKey(const ValueKey('link-in-bio-back')), findsNothing);
    expect(_referenceNavButton('ลิงก์ร้าน'), findsOneWidget);

    await _tapReferenceNavButton(tester, 'บัญชี');

    expect(find.text('บัญชีของฉัน'), findsOneWidget);
    expect(find.text('PostDee Seller'), findsOneWidget);
    expect(find.text('seller@example.com'), findsOneWidget);
    expect(find.text('โหมดทดสอบ'), findsNothing);
    expect(find.text('เชื่อมต่อแล้ว 0/4 ช่องทาง'), findsNothing);
    expect(find.text('โหลดข้อมูลช่องทางไม่สำเร็จ'), findsWidgets);
    expect(find.text('พร้อมลอง UI'), findsNothing);
    final connectionsAction =
        find.byKey(const ValueKey('profile-connections-row'));
    await tester.scrollUntilVisible(
      connectionsAction,
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(connectionsAction, findsOneWidget);
    expect(find.text('เทมเพลตแคปชั่น'), findsNothing);
    expect(find.text('ลิงก์หน้าโปรไฟล์'), findsNothing);
    expect(find.text('จัดการแคปชั่นที่ใช้บ่อย'), findsNothing);
  });
}
