// Renders the reminder channel screens (owner 2026-12-16) for the owner to
// look at: the account type sheet offering a reminder, the same sheet on
// the free plan, the name sheet, Connect channels with a reminder channel,
// the finish screen before and after the hand-off and once posted, and the
// Home card. Writes PNGs only when POSTDEE_UI_CAPTURE_DIR is set; otherwise
// it only checks that each scene draws without an error.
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
import 'package:postdee_mobile/features/platforms/connect_account_type_sheet.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/reminders/reminder_channel_name_sheet.dart';
import 'package:postdee_mobile/features/reminders/reminder_clip_downloader.dart';
import 'package:postdee_mobile/features/reminders/reminder_finish_screen.dart';
import 'package:postdee_mobile/features/reminders/reminder_home_card.dart';
import 'package:postdee_mobile/features/reminders/reminder_share_channel.dart';
import 'package:postdee_mobile/features/shared/postdee_sheet.dart';

const _directory = String.fromEnvironment('POSTDEE_UI_CAPTURE_DIR');
const _captureKey = ValueKey('reminder-channels-capture');

Finder _key(String value) => find.byKey(ValueKey(value));

class _Host {
  BuildContext? context;
}

Widget _app(Widget home, {_Host? host}) {
  AppTheme.applyThemeMode(ThemeMode.light);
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
      theme: AppTheme.light,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: Builder(builder: (context) {
        host?.context = context;
        return home;
      }),
    ),
  );
}

Widget get _blankPage => Scaffold(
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
      for (final name in [
        'instagram_reels',
        'facebook_reels',
        'tiktok',
        'youtube_shorts',
        'threads',
      ]) {
        await precacheImage(
            AssetImage('assets/images/platforms/$name.png'), context);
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

void _phone(WidgetTester tester, {double height = 960}) {
  tester.view.physicalSize = Size(393, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// [sheet] over a plain page, then [then], then a capture.
Future<void> _renderSheet(WidgetTester tester, String name, Widget sheet,
    {Future<void> Function()? then}) async {
  _phone(tester);
  await _fonts(tester);
  final host = _Host();
  await tester.pumpWidget(_app(_blankPage, host: host));
  await _images(tester, host.context!);
  showPostDeeSheet<void>(context: host.context!, builder: (_) => sheet)
      .ignore();
  await tester.pumpAndSettle();
  if (then != null) {
    await then();
    await tester.pumpAndSettle();
  }
  await _capture(tester, name);
}

/// A full page as the app's home.
Future<void> _renderPage(WidgetTester tester, String name, Widget page,
    {double height = 960, Future<void> Function()? then}) async {
  _phone(tester, height: height);
  await _fonts(tester);
  final host = _Host();
  await tester.pumpWidget(_app(page, host: host));
  await _images(tester, host.context!);
  await tester.pumpAndSettle();
  if (then != null) {
    await then();
    await tester.pumpAndSettle();
  }
  await _capture(tester, name);
}

class _ConnectionsApi extends PostDeeApiClient {
  _ConnectionsApi(this.connections);

  final List<SocialConnectionResult> connections;

  SocialConnectionList get _list =>
      SocialConnectionList(connections, reminderChannelsEnabled: true);

  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async => _list;

  @override
  Future<List<SocialConnectionResult>> refreshSocialConnections() async =>
      _list;

  @override
  Future<ExtraAccountSetsStatus> loadExtraAccountSets() async =>
      throw const ApiException('offline');

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async =>
      throw const ApiException('offline');
}

class _FinishApi extends PostDeeApiClient {
  _FinishApi(this.rows);

  List<PostReminder> rows;

  @override
  Future<PostReminders> loadPostReminders(String postId) async =>
      PostReminders(postId: postId, postStatus: 'PUBLISHING', reminders: rows);

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async =>
      throw const ApiException('offline');

  @override
  Future<ReminderResultAnswer> sendReminderResult(
          String postId, String platform, ReminderResult result) async =>
      ReminderResultAnswer(
          postId: postId,
          postStatus: 'PUBLISHED',
          reminder: PostReminder(
              platform: platform,
              caption: '',
              state: ReminderState.posted,
              confirmedAt: DateTime.utc(2026, 12, 16, 4, 12)));
}

class _Share extends ReminderShareChannel {
  _Share() : super(isWeb: false, isAndroid: () => true);

  @override
  Future<ReminderHandOff> handOff({
    required File clip,
    required String caption,
    required ReminderTarget target,
  }) async =>
      const ReminderHandOff(ReminderHandOffPath.sharedToApp,
          app: ReminderTargetApp.instagram, captionCopied: true);
}

class _Downloader implements ReminderClipDownloader {
  @override
  Future<File> download(Uri url,
          {required String fileName, ReminderClipProgress? onProgress}) async =>
      File('reminder_clips/capture/$fileName');

  @override
  Future<void> delete(File clip) async {}
}

final _dueInstagram = PostReminder(
  platform: 'INSTAGRAM_REELS',
  caption: 'เสื้อยืดคอกลม ผ้านุ่ม ใส่สบาย ลด 30% ถึงคืนนี้เท่านั้น\n'
      '#เสื้อยืด #ของมันต้องมี',
  state: ReminderState.due,
  displayName: 'ร้านของฉัน',
  accountKind: ReminderAccountKind.personal,
  videoDownloadUrl: Uri.parse('https://media.example.test/clip.mp4'),
  notifiedAt: DateTime.utc(2026, 12, 16, 3),
  expiresAt: DateTime.utc(2026, 12, 23, 3),
);

final _dueGroup = PostReminder(
  platform: 'FACEBOOK_REELS',
  caption: _dueInstagram.caption,
  state: ReminderState.due,
  displayName: 'กลุ่มแม่ค้าออนไลน์',
  accountKind: ReminderAccountKind.group,
  videoDownloadUrl: Uri.parse('https://media.example.test/clip.mp4'),
  notifiedAt: DateTime.utc(2026, 12, 16, 3),
  expiresAt: DateTime.utc(2026, 12, 23, 3),
);

Widget _finish(List<PostReminder> rows) => ReminderFinishScreen(
    postId: 'post-capture',
    apiClient: _FinishApi(rows),
    shareChannel: _Share(),
    downloader: _Downloader());

PostSummaryResult _waitingPost(String id, String caption, String platform,
        DateTime notifiedAt) =>
    PostSummaryResult(
      id: id,
      caption: caption,
      videoS3Key: 'k',
      platforms: [platform],
      status: 'PUBLISHING',
      createdAt: DateTime.utc(2026, 12, 16, 2),
      platformResults: [
        PostPlatformResult(
          postId: id,
          platform: platform,
          status: 'PENDING',
          deliveryMode: reminderDeliveryMode,
          memberAction: ReminderState.due,
          memberNotifiedAt: notifiedAt,
        ),
      ],
    );

void main() {
  setUp(() => PostDeeAuthSessionStore.instance
      .signIn(const AuthSession(userId: 'owner-a', idToken: 'token')));
  tearDown(() {
    PostDeeAuthSessionStore.instance.clear();
    AppTheme.applyThemeMode(ThemeMode.dark);
  });

  testWidgets('Instagram picker offering a reminder', (tester) async {
    await _renderSheet(
        tester,
        '01-instagram-picker-reminder',
        const ConnectAccountTypeSheet(
            platform: SocialPlatform.instagramReels,
            offersFacebookLogin: true,
            offersReminder: true));
  });

  testWidgets('Instagram personal reminder option', (tester) async {
    await _renderSheet(
        tester,
        '02-instagram-personal-reminder',
        const ConnectAccountTypeSheet(
            platform: SocialPlatform.instagramReels,
            offersFacebookLogin: true,
            offersReminder: true),
        then: () => tester.tap(_key('connect-account-type-personal')));
    expect(_key('connect-account-type-reminder-PERSONAL'), findsOneWidget);
  });

  testWidgets('Facebook group reminder option', (tester) async {
    await _renderSheet(
        tester,
        '03-facebook-group-reminder',
        const ConnectAccountTypeSheet(
            platform: SocialPlatform.facebookReels, offersReminder: true),
        then: () => tester.tap(_key('connect-account-type-group')));
    expect(_key('connect-account-type-reminder-GROUP'), findsOneWidget);
  });

  testWidgets('free plan Instagram picker', (tester) async {
    await _renderSheet(
        tester,
        '04-free-plan-instagram-picker',
        const ConnectAccountTypeSheet(
            platform: SocialPlatform.instagramReels,
            offersFacebookLogin: true,
            offersReminder: true,
            automaticNeedsPlan: true));
    expect(_key('connect-account-type-free-plan'), findsOneWidget);
  });

  testWidgets('free plan Facebook picker', (tester) async {
    await _renderSheet(
        tester,
        '05-free-plan-facebook-picker',
        const ConnectAccountTypeSheet(
            platform: SocialPlatform.facebookReels,
            offersReminder: true,
            automaticNeedsPlan: true));
  });

  testWidgets('free plan Instagram personal reminder option', (tester) async {
    await _renderSheet(
        tester,
        '06-free-plan-instagram-personal-reminder',
        const ConnectAccountTypeSheet(
            platform: SocialPlatform.instagramReels,
            offersFacebookLogin: true,
            offersReminder: true,
            automaticNeedsPlan: true),
        then: () => tester.tap(_key('connect-account-type-personal')));
    expect(_key('connect-account-type-reminder-plans'), findsOneWidget);
  });

  testWidgets('name sheet', (tester) async {
    await _renderSheet(
        tester,
        '07-name-sheet',
        ReminderChannelNameSheet(
            kind: ReminderAccountKind.personal, save: (_) async {}));
  });

  testWidgets('Connect channels with reminder channels', (tester) async {
    // Since 2026-12-18 each kind is a platform of its own: Instagram's
    // professional and personal accounts, and a Facebook Page's group, sit
    // in their brand's group.
    await _renderPage(
        tester,
        '08-connections-with-reminder',
        ConnectionsScreen(
            apiClient: _ConnectionsApi(const [
              SocialConnectionResult(
                  platform: 'TIKTOK',
                  connected: true,
                  displayName: '@myshop',
                  connectionId: 'tt-1'),
              SocialConnectionResult(
                  platform: 'YOUTUBE_SHORTS', connected: false),
              SocialConnectionResult(
                  platform: 'INSTAGRAM_REELS',
                  connected: true,
                  displayName: '@myshop.ig',
                  connectionId: 'ig-1'),
              SocialConnectionResult(
                  platform: 'FACEBOOK_REELS', connected: false),
              SocialConnectionResult(
                  platform: 'INSTAGRAM_PERSONAL',
                  connected: true,
                  displayName: 'ร้านของฉัน',
                  connectionId: 'rem-ig',
                  deliveryMode: reminderDeliveryMode,
                  accountKind: ReminderAccountKind.personal),
              SocialConnectionResult(
                  platform: 'FACEBOOK_PROFILE', connected: false),
              SocialConnectionResult(
                  platform: 'FACEBOOK_GROUP',
                  connected: true,
                  displayName: 'กลุ่มแม่ค้าออนไลน์',
                  connectionId: 'rem-fb',
                  deliveryMode: reminderDeliveryMode,
                  accountKind: ReminderAccountKind.group),
            ]),
            launchConnectUrl: (_) async => true),
        height: 1300);
    expect(_key('profile-platform-group-INSTAGRAM_REELS'), findsOneWidget);
    expect(_key('reminder-channel-row-INSTAGRAM_PERSONAL'), findsOneWidget);
    expect(_key('reminder-channel-row-FACEBOOK_GROUP'), findsOneWidget);
  });

  testWidgets('free plan Connect channels', (tester) async {
    await _renderPage(
        tester,
        '09-free-plan-connections',
        ConnectionsScreen(
            apiClient: _ConnectionsApi(const [
              SocialConnectionResult(
                  platform: 'TIKTOK',
                  connected: true,
                  displayName: '@myshop',
                  connectionId: 'tt-1'),
              SocialConnectionResult(
                  platform: 'YOUTUBE_SHORTS', connected: false),
              SocialConnectionResult(
                  platform: 'INSTAGRAM_REELS',
                  connected: false,
                  planLocked: true),
              SocialConnectionResult(
                  platform: 'FACEBOOK_REELS',
                  connected: false,
                  planLocked: true),
            ]),
            openPlans: (_) async {},
            launchConnectUrl: (_) async => true),
        height: 1100);
    expect(_key('profile-platform-connect-INSTAGRAM_REELS'), findsOneWidget);
  });

  testWidgets('finish screen, due', (tester) async {
    await _renderPage(tester, '10-finish-due', _finish([_dueInstagram, _dueGroup]),
        height: 1300);
  });

  testWidgets('finish screen, after the hand-off', (tester) async {
    await _renderPage(tester, '11-finish-after-hand-off', _finish([_dueInstagram]),
        then: () async {
      await tester.tap(_key('reminder-finish-hand-off-INSTAGRAM_REELS'));
      await tester.pumpAndSettle();
    });
    expect(_key('reminder-finish-next-sharedToApp-INSTAGRAM_REELS'),
        findsOneWidget);
  });

  testWidgets('finish screen, posted', (tester) async {
    await _renderPage(tester, '12-finish-posted', _finish([_dueInstagram]),
        then: () async {
      await tester.tap(_key('reminder-finish-posted-INSTAGRAM_REELS'));
      await tester.pumpAndSettle();
      // The saved toast fades; the capture shows the card.
      await tester.pump(const Duration(seconds: 5));
    });
    expect(_key('reminder-finish-state-POSTED'), findsOneWidget);
  });

  testWidgets('Home card', (tester) async {
    await _renderPage(
        tester,
        '13-home-card',
        Scaffold(
          body: DecoratedBox(
            decoration: AppTheme.screenBackground,
            child: SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(AppTheme.spaceLg),
                children: [
                  ReminderHomeCard(posts: [
                    _waitingPost(
                        'p1',
                        'เสื้อยืดคอกลม ผ้านุ่ม ใส่สบาย ลด 30%',
                        'INSTAGRAM_REELS',
                        DateTime.utc(2026, 12, 16, 3)),
                    _waitingPost('p2', 'ไลฟ์สดคืนนี้ 2 ทุ่ม', 'FACEBOOK_REELS',
                        DateTime.utc(2026, 12, 16, 1)),
                  ], onOpen: (_) {}),
                ],
              ),
            ),
          ),
        ),
        height: 600);
    expect(_key('reminder-home-card'), findsOneWidget);
  });
}
