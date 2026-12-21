import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/language_controller.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/home/home_screen.dart';
import 'package:postdee_mobile/features/notifications/push_notification.dart';
import 'package:postdee_mobile/features/shell/postdee_shell.dart';
import 'package:postdee_mobile/features/web_composer/web_composer_channel_sets.dart';
import 'package:postdee_mobile/features/web_composer/web_composer_form_memory.dart';
import 'package:postdee_mobile/features/web_composer/web_composer_screen.dart';
import 'package:postdee_mobile/features/web_composer/web_video_file.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'support/line_break_expectations.dart';
import 'support/test_publish_draft_store.dart';
import 'support/web_composer_fakes.dart';

// The website's create-post page, competitor study batch 2 (2026-12-22):
// the website page header with a breadcrumb back to where it was opened,
// the AI button that says it writes from the clip, the account's saved
// channel sets, and the caption and channels kept on the device for a tab
// closed by accident.

const _owner = 'web-composer-batch2-owner';

/// A gateway that also reads the account's saved channel sets.
class _SetsGateway extends FakeWebComposerGateway
    implements WebComposerChannelPresetSource {
  List<ChannelPresetResult> presets = const [];
  Object? presetsError;
  int presetLoads = 0;

  @override
  Future<ChannelPresetListResult> loadChannelPresets() async {
    presetLoads += 1;
    final error = presetsError;
    if (error != null) throw error;
    return ChannelPresetListResult(presets: presets, limit: 3);
  }
}

ChannelPresetResult _preset(String id, String name, List<String> platforms,
        {Map<String, String> accounts = const {}}) =>
    ChannelPresetResult(id: id, name: name, channels: [
      for (final platform in platforms)
        ChannelPresetChannel(
          platform: platform,
          connectionId: accounts[platform],
          settings: platform == 'TIKTOK'
              ? const {'mode': 'directPost'}
              : const <String, Object?>{},
        ),
    ]);

Finder _key(String value) => find.byKey(ValueKey(value));

bool _switchOn(WidgetTester tester, String platform) => tester
    .widget<SwitchListTile>(_key('web-composer-channel-$platform'))
    .value;

String _captionText(WidgetTester tester) =>
    tester.widget<TextField>(_key('web-composer-caption')).controller!.text;

void main() {
  late _SetsGateway gateway;
  late FakeWebVideoPicker picker;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PostDeeAuthSessionStore.instance
        .signIn(const AuthSession(userId: _owner, idToken: 'token'));
    gateway = _SetsGateway();
    picker = FakeWebVideoPicker();
  });
  tearDown(PostDeeAuthSessionStore.instance.clear);

  /// The page pushed over an empty app, without the website shell.
  Future<void> pump(
    WidgetTester tester, {
    String language = 'en',
    Size size = const Size(1280, 2600),
    String? initialCaption,
    Set<String> initialPlatformApiValues = const {},
    WebVideoProber? probe,
  }) async {
    useWebLayout();
    setWebScreen(tester, size);
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigator,
      theme: AppTheme.light,
      locale: Locale(language),
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: PostDeeLocalizations.supportedLocales,
      home: const Scaffold(body: SizedBox.expand()),
    ));
    unawaited(navigator.currentState!.push<bool>(MaterialPageRoute<bool>(
      builder: (_) => WebComposerScreen(
        gateway: gateway,
        pickVideoFile: picker.call,
        probeVideo: probe ?? fakeProbe(),
        openConnections: (_) async {},
        initialCaption: initialCaption,
        initialPlatformApiValues: initialPlatformApiValues,
      ),
    )));
    await tester.pumpAndSettle();
  }

  /// What closing the browser tab does to the page: it is gone, nothing
  /// it would do on leaving runs.
  Future<void> closeTab(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  }

  Future<String?> stored() async =>
      (await SharedPreferences.getInstance()).getString(
          SharedPreferencesWebComposerFormStore.preferenceKey(_owner));

  group('header', () {
    MaterialApp shellApp(PostDeeShell shell, String language) => MaterialApp(
          theme: PostDeeLayout.withWebPageFrames(AppTheme.light,
              background: () => AppTheme.screenBackground),
          locale: Locale(language),
          supportedLocales: PostDeeLocalizations.supportedLocales,
          localizationsDelegates: const [
            PostDeeLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: shell,
        );

    Future<void> pumpShell(WidgetTester tester, Size size,
        {String language = 'en'}) async {
      SharedPreferences.setMockInitialValues({'postdee_onboarding_seen': true});
      final controller =
          PostDeeLanguageController(initialLocale: Locale(language));
      addTearDown(controller.dispose);
      addTearDown(PostDeeNotificationCenter.instance.clear);
      useWebLayout();
      setWebScreen(tester, size);
      await tester.pumpWidget(shellApp(
          PostDeeShell(
            languageController: controller,
            uploaderDraftStore: TestPublishDraftStore(ownerUserId: _owner),
            loadSubscription: () async => webSubscription(),
            pickVideo: () async => null,
            loadRecentPosts: () async => const [],
            loadScheduledPosts: () async => const [],
            loadSocialConnections: () async => allWebConnections(),
          ),
          language));
      await tester.pumpAndSettle();
    }

    Finder header() => _key('web-composer-page-header');

    for (final size in const [
      Size(1440, 900),
      Size(1366, 768),
      Size(1280, 800),
      Size(1024, 768),
    ]) {
      testWidgets(
          'opened from Calendar it reads "Calendar / Create post" at '
          '${size.width.toInt()} px', (tester) async {
        await pumpShell(tester, size);
        await tester.tap(_key('web-nav-calendar'));
        await tester.pumpAndSettle();
        await tester.tap(_key('web-nav-create'));
        await tester.pumpAndSettle();

        expect(header(), findsOneWidget);
        expect(
            find.descendant(of: header(), matching: find.text('Calendar')),
            findsOneWidget);
        expect(
            find.descendant(
                of: header(), matching: find.text('Create post')),
            findsOneWidget);
        expect(
            tester.getSize(header()).height,
            greaterThanOrEqualTo(PostDeeWebMetrics.headerHeight));
        // A page with breadcrumbs has no bell, and no close button.
        expect(
            find.descendant(
                of: header(),
                matching: _key('web-header-notifications')),
            findsNothing);
        expect(find.byIcon(Icons.close_rounded), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the breadcrumb leaves through the same check as the close '
        'button', (tester) async {
      await pumpShell(tester, const Size(1280, 800));
      await tester.tap(_key('web-nav-calendar'));
      await tester.pumpAndSettle();
      await tester.tap(_key('web-nav-create'));
      await tester.pumpAndSettle();
      final caption = _key('web-composer-caption');
      await tester.ensureVisible(caption);
      await tester.enterText(caption, 'Mango sticky rice');
      await tester.pumpAndSettle();

      await tester.tap(_key('web-composer-close'));
      await tester.pumpAndSettle();
      expect(find.text('Leave this page?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.byType(WebComposerScreen), findsOneWidget);

      await tester.tap(_key('web-composer-close'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      expect(find.byType(WebComposerScreen), findsNothing);
      expect(find.byKey(const ValueKey('web-page-header')), findsWidgets);
    });

    testWidgets('Thai names the page it came from', (tester) async {
      await pumpShell(tester, const Size(1440, 900), language: 'th');
      await tester.tap(_key('web-nav-create'));
      await tester.pumpAndSettle();
      expect(
          find.descendant(of: header(), matching: find.text('หน้าหลัก')),
          findsOneWidget);
      expect(
          find.descendant(of: header(), matching: find.text('สร้างโพสต์')),
          findsOneWidget);
    });

    testWidgets('a narrow window keeps the close button', (tester) async {
      await pumpShell(tester, const Size(390, 844));
      final home = tester.widget<HomeScreen>(find.byType(HomeScreen));
      unawaited(home.onCreatePost!());
      await tester.pumpAndSettle();
      expect(find.byType(WebComposerScreen), findsOneWidget);
      expect(header(), findsNothing);
      expect(
          find.descendant(
              of: _key('web-composer-close'),
              matching: find.byIcon(Icons.close_rounded)),
          findsOneWidget);
    });

    testWidgets('without the shell a wide window still gets the page header',
        (tester) async {
      await pump(tester, size: const Size(1440, 900));
      expect(header(), findsOneWidget);
      expect(find.descendant(of: header(), matching: find.text('Home')),
          findsOneWidget);
      // The form lines up with the header's breadcrumb.
      final title = tester.getTopLeft(find.descendant(
          of: header(), matching: find.text('Home')));
      final video = tester.getTopLeft(find.text('Video'));
      expect(video.dx, closeTo(title.dx, AppTheme.spaceSm));
      expect(tester.takeException(), isNull);
    });
  });

  group('AI button', () {
    testWidgets('says it writes from the clip, outlined beside the caption',
        (tester) async {
      await pump(tester);
      final button = _key('web-composer-ai-caption');
      expect(
          find.descendant(
              of: button, matching: find.text('Write with AI from the clip')),
          findsOneWidget);
      expect(tester.widget(button), isA<OutlinedButton>());

      // It sends the chosen clip itself to the AI.
      await pickWebVideo(tester, picker, webVideo());
      await tapKey(tester, 'web-composer-ai-caption');
      expect(gateway.uploadRequests.single.purpose, 'ai-caption-video');
      expect(gateway.captionRequests.single.videoS3Key,
          'ai-captions/clip-1.mp4');
    });

    testWidgets('Thai label', (tester) async {
      await pump(tester, language: 'th');
      expect(
          find.descendant(
              of: _key('web-composer-ai-caption'),
              matching: find.text('ให้ AI เขียนจากคลิป')),
          findsOneWidget);
    });
  });

  group('saved channel sets', () {
    testWidgets('a set chooses exactly its channels and names the missing one '
        'once', (tester) async {
      gateway.presets = [
        _preset('daily', 'Daily', ['TIKTOK', 'YOUTUBE_SHORTS', 'THREADS']),
        _preset('fb', 'Facebook only', ['FACEBOOK_REELS']),
      ];
      await pump(tester);
      expect(_key('web-composer-channel-sets'), findsOneWidget);
      expect(find.text('Saved channel sets'), findsOneWidget);
      await toggleChannel(tester, 'INSTAGRAM_REELS');

      await tapKey(tester, 'web-composer-channel-set-daily');

      expect(_switchOn(tester, 'TIKTOK'), isTrue);
      expect(_switchOn(tester, 'YOUTUBE_SHORTS'), isTrue);
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isFalse);
      expect(_switchOn(tester, 'FACEBOOK_REELS'), isFalse);
      expect(
          tester
              .widget<ChoiceChip>(_key('web-composer-channel-set-daily'))
              .selected,
          isTrue);
      expect(
          tester.widget<ChoiceChip>(_key('web-composer-channel-set-fb')).selected,
          isFalse);
      final notice = _key('web-composer-channel-set-notice');
      expect(find.descendant(of: notice, matching: find.byType(Text)),
          findsOneWidget);
      expect(findDisplayText('Not connected: Threads'), findsOneWidget);
      // TikTok's choices are never part of a set: it still asks.
      expect(
          tester
              .widget<Text>(_key('web-composer-settings-status-TIKTOK'))
              .data,
          'Needs setup before posting');

      // Another change: the set is no longer what the post uses.
      await toggleChannel(tester, 'FACEBOOK_REELS');
      expect(
          tester
              .widget<ChoiceChip>(_key('web-composer-channel-set-daily'))
              .selected,
          isFalse);
      expect(notice, findsNothing);

      // A set that worked says nothing more.
      await tapKey(tester, 'web-composer-channel-set-fb');
      expect(_switchOn(tester, 'FACEBOOK_REELS'), isTrue);
      expect(_switchOn(tester, 'TIKTOK'), isFalse);
      expect(notice, findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('no sets, a failed read or an older gateway shows no row',
        (tester) async {
      await pump(tester);
      expect(gateway.presetLoads, 1);
      expect(_key('web-composer-channel-sets'), findsNothing);

      gateway = _SetsGateway()..presetsError = const ApiException('down');
      await pump(tester);
      expect(_key('web-composer-channel-sets'), findsNothing);
      expect(find.text('Saved channel sets'), findsNothing);
    });

    testWidgets('a channel the clip does not fit stays off and its row says '
        'why', (tester) async {
      gateway.presets = [
        _preset('daily', 'Daily', ['TIKTOK', 'YOUTUBE_SHORTS']),
      ];
      await pump(tester,
          probe: fakeProbe(duration: const Duration(minutes: 4)));
      await pickWebVideo(tester, picker, webVideo());

      await tapKey(tester, 'web-composer-channel-set-daily');
      expect(_switchOn(tester, 'TIKTOK'), isTrue);
      expect(_switchOn(tester, 'YOUTUBE_SHORTS'), isFalse);
      expect(_key('web-composer-channel-reason-YOUTUBE_SHORTS'),
          findsOneWidget);
      expect(_key('web-composer-channel-set-notice'), findsNothing);
      expect(
          tester
              .widget<ChoiceChip>(_key('web-composer-channel-set-daily'))
              .selected,
          isTrue,
          reason: 'everything the set can choose now is chosen');
    });

    testWidgets('a set of the second account set moves the post there',
        (tester) async {
      gateway.connections = twoAccountSets();
      gateway.presets = [
        _preset('second', 'Second shop', ['TIKTOK', 'INSTAGRAM_REELS'],
            accounts: {'TIKTOK': 'tiktok-2', 'INSTAGRAM_REELS': 'instagram_reels-2'}),
      ];
      await pump(tester);
      expect(find.text('Shop TIKTOK 1'), findsOneWidget);

      await tapKey(tester, 'web-composer-channel-set-second');
      expect(find.text('Shop TIKTOK 2'), findsOneWidget);
      expect(_switchOn(tester, 'TIKTOK'), isTrue);
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isTrue);
      expect(_key('web-composer-channel-set-notice'), findsNothing);
    });
  });

  group('unfinished caption and channels', () {
    Future<void> writeAndClose(WidgetTester tester) async {
      await pump(tester);
      await tester.enterText(_key('web-composer-caption'), 'Mango sticky rice');
      await toggleChannel(tester, 'TIKTOK');
      await toggleChannel(tester, 'INSTAGRAM_REELS');
      await closeTab(tester);
    }

    testWidgets('come back after the tab was closed, with a way to clear',
        (tester) async {
      await writeAndClose(tester);
      expect(await stored(), contains('Mango sticky rice'));

      await pump(tester);
      expect(_captionText(tester), 'Mango sticky rice');
      expect(_switchOn(tester, 'TIKTOK'), isTrue);
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isTrue);
      expect(_switchOn(tester, 'YOUTUBE_SHORTS'), isFalse);
      expect(findDisplayText('Your unfinished caption and channels are back.'),
          findsOneWidget);
      // TikTok's choices do not come back: it asks again.
      expect(
          tester
              .widget<Text>(_key('web-composer-settings-status-TIKTOK'))
              .data,
          'Needs setup before posting');
      expect(find.text('clip.mp4'), findsNothing, reason: 'never the video');

      await tapKey(tester, 'web-composer-restored-clear');
      expect(_captionText(tester), isEmpty);
      expect(_switchOn(tester, 'TIKTOK'), isFalse);
      expect(_key('web-composer-restored'), findsNothing);
      expect(await stored(), isNull);

      await closeTab(tester);
      await pump(tester);
      expect(_captionText(tester), isEmpty);
    });

    testWidgets('Thai line and button', (tester) async {
      await writeAndClose(tester);
      await pump(tester, language: 'th');
      expect(findDisplayText('นำแคปชั่นและช่องทางที่ค้างไว้กลับมาแล้ว'),
          findsOneWidget);
      expect(
          find.descendant(
              of: _key('web-composer-restored-clear'),
              matching: find.text('ล้าง')),
          findsOneWidget);
    });

    testWidgets('a channel no longer connected stays off', (tester) async {
      await writeAndClose(tester);
      gateway.connections = [
        webConnection('TIKTOK', connected: false),
        webConnection('INSTAGRAM_REELS'),
      ];
      await pump(tester);
      expect(_captionText(tester), 'Mango sticky rice');
      expect(_switchOn(tester, 'INSTAGRAM_REELS'), isTrue);
      expect(_key('web-composer-connect-TIKTOK'), findsOneWidget);

      gateway.connections = [webConnection('YOUTUBE_SHORTS')];
      await closeTab(tester);
      await pump(tester);
      expect(_captionText(tester), 'Mango sticky rice');
      expect(findDisplayText('Your unfinished caption is back.'),
          findsOneWidget);
    });

    testWidgets('a sent post leaves nothing to bring back', (tester) async {
      await pump(tester);
      await tester.enterText(_key('web-composer-caption'), 'Mango sticky rice');
      await toggleChannel(tester, 'INSTAGRAM_REELS');
      await pickWebVideo(tester, picker, webVideo());
      expect(await stored(), isNotNull);

      await tapKey(tester, 'web-composer-submit');
      expect(_key('web-composer-success'), findsOneWidget);
      expect(await stored(), isNull);

      await closeTab(tester);
      await pump(tester);
      expect(_captionText(tester), isEmpty);
      expect(_key('web-composer-restored'), findsNothing);
    });

    testWidgets('leaving on purpose forgets it', (tester) async {
      await pump(tester);
      await tester.enterText(_key('web-composer-caption'), 'Mango sticky rice');
      await tester.pumpAndSettle();
      await tapKey(tester, 'web-composer-close');
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      expect(await stored(), isNull);
    });

    testWidgets('another account never sees it', (tester) async {
      await writeAndClose(tester);
      PostDeeAuthSessionStore.instance
          .signIn(const AuthSession(userId: 'someone-else', idToken: 't2'));
      await pump(tester);
      expect(_captionText(tester), isEmpty);
      expect(_switchOn(tester, 'TIKTOK'), isFalse);
      expect(_key('web-composer-restored'), findsNothing);
    });

    testWidgets('"post again" opens with its own content and keeps nothing '
        'old on screen', (tester) async {
      await writeAndClose(tester);
      await pump(tester,
          initialCaption: 'Second batch',
          initialPlatformApiValues: const {'YOUTUBE_SHORTS'});
      expect(_captionText(tester), 'Second batch');
      expect(_switchOn(tester, 'YOUTUBE_SHORTS'), isTrue);
      expect(_switchOn(tester, 'TIKTOK'), isFalse);
      expect(_key('web-composer-restored'), findsNothing);
      // Nothing was changed yet, so the earlier caption is still kept.
      expect(await stored(), contains('Mango sticky rice'));
    });

    test('a form another tab already sent is not brought back', () async {
      const store = SharedPreferencesWebComposerFormStore();
      await store.write(_owner, const WebComposerSavedForm(caption: 'Sent'));
      // The other tab clears the browser's storage, not this tab's copy.
      await SharedPreferencesStorePlatform.instance.remove(
          'flutter.${SharedPreferencesWebComposerFormStore.preferenceKey(_owner)}');
      expect(await store.read(_owner), isNull);
    });

    testWidgets('signed out keeps nothing', (tester) async {
      PostDeeAuthSessionStore.instance.clear();
      await pump(tester);
      await tester.enterText(_key('web-composer-caption'), 'Mango sticky rice');
      await tester.pumpAndSettle();
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getKeys(), isEmpty);
    });
  });

  for (final width in const [776.0, 1032.0]) {
    testWidgets('the sets row and the brought-back line fit a '
        '${width.toInt()} px content area in Thai at 1.3x text',
        (tester) async {
      gateway.presets = [
        _preset('daily', 'ชุดขายของทุกวันตอนเย็นหลังเลิกงาน',
            ['TIKTOK', 'YOUTUBE_SHORTS', 'THREADS']),
        _preset('fb', 'เฟซบุ๊กอย่างเดียว', ['FACEBOOK_REELS']),
      ];
      await pump(tester, language: 'th');
      await tester.enterText(_key('web-composer-caption'), 'ข้าวเหนียวมะม่วง');
      await toggleChannel(tester, 'TIKTOK');
      await closeTab(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(tester, language: 'th', size: Size(width, 2600));
      await tapKey(tester, 'web-composer-channel-set-daily');
      expect(_key('web-composer-restored'), findsOneWidget);
      expect(_key('web-composer-channel-set-notice'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  test('the saved form reads only what the page wrote', () {
    expect(WebComposerSavedForm.tryParse({'version': 2, 'caption': 'x'}),
        isNull);
    expect(WebComposerSavedForm.tryParse({'version': 1, 'caption': '  '}),
        isNull);
    final form = WebComposerSavedForm.tryParse({
      'version': 1,
      'caption': 'Hi',
      'platforms': ['TIKTOK', 3],
      'accountSet': 2,
    })!;
    expect(form.platforms, ['TIKTOK']);
    expect(form.accountSet, 2);
  });
}
