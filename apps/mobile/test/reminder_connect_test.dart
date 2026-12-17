import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/layout/postdee_layout.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/connect_account_type_sheet.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/reminders/reminder_channel_name_sheet.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';

// Reminder channels (2026-12-16) on the connect path: the account type
// sheet offers a reminder channel for the kinds that cannot post
// automatically only while the server's switch is on, the name sheet
// checks the name, and the channels page shows a reminder channel with
// rename and remove instead of connected / disconnect.

Finder _key(String value) => find.byKey(ValueKey(value));

String _plain(String text) =>
    text.replaceAll(postDeeWordJoiner, '').replaceAll(' ', ' ');

Finder _text(String value) => find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        _plain(widget.data ?? widget.textSpan?.toPlainText() ?? '') == value,
    description: 'text "$value"');

Widget _app(Widget home, {Locale locale = const Locale('th')}) {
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
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: child!,
    ),
    home: home,
  );
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void _tallView(WidgetTester tester, {Size size = const Size(420, 1600)}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

class _SheetHost extends StatefulWidget {
  const _SheetHost({required this.platform, required this.offersReminder});

  final SocialPlatform platform;
  final bool offersReminder;

  @override
  State<_SheetHost> createState() => _SheetHostState();
}

class _SheetHostState extends State<_SheetHost> {
  final results = <ConnectAccountType?>[];

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: FilledButton(
            key: const ValueKey('open'),
            onPressed: () async {
              final type = await showConnectAccountTypeSheet(
                context: context,
                platform: widget.platform,
                offersReminder: widget.offersReminder,
              );
              setState(() => results.add(type));
            },
            child: const Text('open'),
          ),
        ),
      );
}

List<ConnectAccountType?> _results(WidgetTester tester) =>
    tester.state<_SheetHostState>(find.byType(_SheetHost)).results;

class _Api extends PostDeeApiClient {
  _Api(this.connections, {this.enabled = true});

  List<SocialConnectionResult> connections;
  bool enabled;
  Object? createError;
  final created = <({String platform, String name, String kind, int? set})>[];
  final renamed = <({String platform, String? name})>[];
  final disconnected = <String>[];
  final links = <String>[];

  @override
  Future<SocialConnectLinkResult> createSocialConnectionLink(String platform,
      {String? returnTarget, int? setNumber}) async {
    links.add(platform);
    throw const ApiException('offline');
  }

  SocialConnectionList get _list =>
      SocialConnectionList(connections, reminderChannelsEnabled: enabled);

  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async => _list;

  @override
  Future<List<SocialConnectionResult>> refreshSocialConnections() async =>
      _list;

  @override
  Future<ReminderChannelSaveResult> createReminderChannel(String platform,
      {required String displayName,
      required ReminderAccountKind accountKind,
      int? setNumber}) async {
    final error = createError;
    if (error != null) throw error;
    created.add((
      platform: platform,
      name: displayName,
      kind: accountKind.apiValue,
      set: setNumber
    ));
    connections = [
      for (final connection in connections)
        if (connection.platform == platform)
          SocialConnectionResult(
              platform: platform,
              connected: true,
              displayName: displayName,
              connectionId: 'rem-$platform',
              deliveryMode: reminderDeliveryMode,
              accountKind: accountKind)
        else
          connection,
    ];
    return ReminderChannelSaveResult(connections: _list);
  }

  @override
  Future<ReminderChannelSaveResult> updateReminderChannel(String platform,
      {String? displayName,
      ReminderAccountKind? accountKind,
      int? setNumber}) async {
    renamed.add((platform: platform, name: displayName));
    connections = [
      for (final connection in connections)
        if (connection.platform == platform)
          SocialConnectionResult(
              platform: platform,
              connected: true,
              displayName: displayName,
              connectionId: connection.connectionId,
              deliveryMode: reminderDeliveryMode,
              accountKind: connection.accountKind)
        else
          connection,
    ];
    return ReminderChannelSaveResult(connections: _list);
  }

  @override
  Future<void> disconnectSocialConnection(String platform,
      {String? connectionId}) async {
    disconnected.add(platform);
    connections = [
      for (final connection in connections)
        if (connection.platform == platform)
          SocialConnectionResult(platform: platform, connected: false)
        else
          connection,
    ];
  }

  @override
  Future<ExtraAccountSetsStatus> loadExtraAccountSets() async =>
      throw const ApiException('offline');

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async =>
      throw const ApiException('offline');
}

List<SocialConnectionResult> _nothingConnected() => const [
      SocialConnectionResult(platform: 'TIKTOK', connected: false),
      SocialConnectionResult(platform: 'YOUTUBE_SHORTS', connected: false),
      SocialConnectionResult(platform: 'INSTAGRAM_REELS', connected: false),
      SocialConnectionResult(platform: 'FACEBOOK_REELS', connected: false),
    ];

List<SocialConnectionResult> _withReminderGroup() => const [
      SocialConnectionResult(platform: 'TIKTOK', connected: false),
      SocialConnectionResult(platform: 'YOUTUBE_SHORTS', connected: false),
      SocialConnectionResult(platform: 'INSTAGRAM_REELS', connected: false),
      SocialConnectionResult(
          platform: 'FACEBOOK_REELS',
          connected: true,
          displayName: 'กลุ่มแม่ค้าออนไลน์',
          connectionId: 'rem-fb',
          deliveryMode: reminderDeliveryMode,
          accountKind: ReminderAccountKind.group),
    ];

/// A free-plan member: Instagram and Facebook are locked for automatic
/// posting and not connected.
List<SocialConnectionResult> _basicMember() => const [
      SocialConnectionResult(
          platform: 'TIKTOK',
          connected: true,
          displayName: '@shop',
          connectionId: 'tt-1'),
      SocialConnectionResult(platform: 'YOUTUBE_SHORTS', connected: false),
      SocialConnectionResult(
          platform: 'INSTAGRAM_REELS', connected: false, planLocked: true),
      SocialConnectionResult(
          platform: 'FACEBOOK_REELS', connected: false, planLocked: true),
    ];

void main() {
  setUp(() => PostDeeAuthSessionStore.instance
      .signIn(const AuthSession(userId: 'owner-a', idToken: 'token')));
  tearDown(() {
    PostDeeAuthSessionStore.instance.clear();
    AppTheme.applyThemeMode(ThemeMode.dark);
  });

  group('account type sheet', () {
    testWidgets('Instagram personal offers a reminder only with the switch',
        (tester) async {
      _tallView(tester);
      await tester.pumpWidget(_app(const _SheetHost(
          platform: SocialPlatform.instagramReels, offersReminder: true)));
      await _tap(tester, _key('open'));
      expect(_text('โพสต์อัตโนมัติไม่ได้ ใช้การแจ้งเตือนให้โพสต์ได้'),
          findsOneWidget);
      await _tap(tester, _key('connect-account-type-personal'));
      expect(_key('connect-account-type-reminder-PERSONAL'), findsOneWidget);
      // The automatic way out stays.
      expect(_key('connect-account-type-reminder-switch'), findsOneWidget);
      // Back returns to the picker.
      await _tap(tester, _key('connect-account-type-reminder-back'));
      expect(_key('connect-account-type-reminder-PERSONAL'), findsNothing);
      await _tap(tester, _key('connect-account-type-personal'));
      await _tap(tester, _key('connect-account-type-reminder-use'));
      expect(_results(tester), [ConnectAccountType.reminderPersonal]);
      expect(ConnectAccountType.reminderPersonal.reminderKind,
          ReminderAccountKind.personal);
    });

    testWidgets('without the switch the sheet is as before', (tester) async {
      _tallView(tester);
      await tester.pumpWidget(_app(const _SheetHost(
          platform: SocialPlatform.instagramReels, offersReminder: false)));
      await _tap(tester, _key('open'));
      expect(_text('ยังเชื่อมไม่ได้ เปลี่ยนเป็นมืออาชีพได้ฟรี'), findsOneWidget);
      await _tap(tester, _key('connect-account-type-personal'));
      expect(_key('connect-account-type-reminder-PERSONAL'), findsNothing);
      expect(_key('connect-account-type-reminder-use'), findsNothing);
    });

    for (final kind in ['profile', 'group']) {
      testWidgets('Facebook $kind offers a reminder or a Page', (tester) async {
        _tallView(tester);
        await tester.pumpWidget(_app(const _SheetHost(
            platform: SocialPlatform.facebookReels, offersReminder: true)));
        await _tap(tester, _key('open'));
        await _tap(tester, _key('connect-account-type-$kind'));
        final page = kind == 'profile' ? 'PROFILE' : 'GROUP';
        expect(_key('connect-account-type-reminder-$page'), findsOneWidget);
        expect(_key('connect-account-type-page-only'), findsNothing);
        await _tap(tester, _key('connect-account-type-reminder-use'));
        expect(_results(tester), [
          kind == 'profile'
              ? ConnectAccountType.reminderProfile
              : ConnectAccountType.reminderGroup
        ]);

        // Connecting a Page instead is still one tap away.
        await _tap(tester, _key('open'));
        await _tap(tester, _key('connect-account-type-$kind'));
        await _tap(tester, _key('connect-account-type-reminder-page'));
        expect(_results(tester).last, ConnectAccountType.page);
      });
    }

    testWidgets('Facebook without the switch explains Pages only',
        (tester) async {
      _tallView(tester);
      await tester.pumpWidget(_app(const _SheetHost(
          platform: SocialPlatform.facebookReels, offersReminder: false)));
      await _tap(tester, _key('open'));
      await _tap(tester, _key('connect-account-type-group'));
      expect(_key('connect-account-type-page-only'), findsOneWidget);
      expect(_key('connect-account-type-reminder-GROUP'), findsNothing);
    });
  });

  group('name sheet', () {
    testWidgets('starts with the kind, checks the name and saves it trimmed',
        (tester) async {
      _tallView(tester);
      final saved = <String>[];
      await tester.pumpWidget(_app(Scaffold(
          body: ReminderChannelNameSheet(
              kind: ReminderAccountKind.personal,
              save: (name) async => saved.add(name)))));
      await tester.pumpAndSettle();
      final field = _key('reminder-channel-name-field');
      expect(tester.widget<TextField>(field).controller!.text,
          'Instagram ส่วนตัว');

      await tester.enterText(field, '   ');
      await _tap(tester, _key('reminder-channel-name-save'));
      expect(find.text('ใส่ชื่อก่อนบันทึก'), findsOneWidget);
      expect(saved, isEmpty);

      await tester.enterText(field, 'ก' * 61);
      await _tap(tester, _key('reminder-channel-name-save'));
      expect(find.text('ตั้งชื่อยาว 1 ถึง 60 ตัวอักษร'), findsOneWidget);
      expect(saved, isEmpty);

      await tester.enterText(field, '  ร้านของฉัน  ');
      await _tap(tester, _key('reminder-channel-name-save'));
      expect(saved, ['ร้านของฉัน']);
    });

    testWidgets('an occupied slot is explained and the sheet stays open',
        (tester) async {
      _tallView(tester);
      await tester.pumpWidget(_app(Scaffold(
          body: ReminderChannelNameSheet(
              kind: ReminderAccountKind.group,
              save: (_) async => throw const ApiException('occupied',
                  statusCode: 409, code: 'SOCIAL_SLOT_OCCUPIED')))));
      await tester.pumpAndSettle();
      await _tap(tester, _key('reminder-channel-name-save'));
      expect(
          find.textContaining('บัญชีนี้เชื่อม Facebook แบบโพสต์อัตโนมัติไว้แล้ว'),
          findsOneWidget);
      expect(_key('reminder-channel-name-sheet'), findsOneWidget);
    });

    testWidgets('renaming starts with the current name in English',
        (tester) async {
      _tallView(tester);
      await tester.pumpWidget(_app(
          Scaffold(
              body: ReminderChannelNameSheet(
                  kind: ReminderAccountKind.profile,
                  initialName: 'My profile',
                  save: (_) async {})),
          locale: const Locale('en')));
      await tester.pumpAndSettle();
      expect(find.text('Rename reminder channel'), findsOneWidget);
      expect(
          tester
              .widget<TextField>(_key('reminder-channel-name-field'))
              .controller!
              .text,
          'My profile');
    });
  });

  group('free plan', () {
    testWidgets(
        'with the switch on, a locked Instagram offers Connect: automatic '
        'kinds open the plans, the personal kind becomes a reminder channel',
        (tester) async {
      _tallView(tester);
      final api = _Api(_basicMember());
      var plansOpened = 0;
      await tester.pumpWidget(_app(ConnectionsScreen(
          apiClient: api,
          openPlans: (_) async => plansOpened += 1,
          launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();

      // The lock stays; the note says only automatic posting needs a plan.
      expect(_key('profile-platform-plan-locked-INSTAGRAM_REELS'),
          findsOneWidget);
      expect(_text('โพสต์อัตโนมัติต้องสมัครแพ็กเกจ ใช้การแจ้งเตือนให้โพสต์ได้ฟรี'),
          findsNWidgets(2));
      expect(_key('profile-platform-plan-locked-action-INSTAGRAM_REELS'),
          findsNothing);
      await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
      expect(_key('connect-account-type-free-plan'), findsOneWidget);
      // The free plan's way in comes first.
      expect(
          tester.getTopLeft(_key('connect-account-type-personal')).dy,
          lessThan(
              tester.getTopLeft(_key('connect-account-type-professional')).dy));

      await _tap(tester, _key('connect-account-type-professional'));
      expect(plansOpened, 1);
      expect(api.links, isEmpty);

      await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
      await _tap(tester, _key('connect-account-type-personal'));
      expect(_key('connect-account-type-reminder-PERSONAL'), findsOneWidget);
      // No automatic way out a free plan cannot use; one link to the plans.
      expect(_key('connect-account-type-reminder-switch'), findsNothing);
      expect(_key('connect-account-type-reminder-plans'), findsOneWidget);
      await _tap(tester, _key('connect-account-type-reminder-use'));
      await _tap(tester, _key('reminder-channel-name-save'));
      expect(api.created.single.kind, 'PERSONAL');
      expect(api.links, isEmpty);
      expect(_key('reminder-channel-row-INSTAGRAM_REELS'), findsOneWidget);
      // A reminder channel is never locked.
      expect(_key('profile-platform-plan-locked-INSTAGRAM_REELS'),
          findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a locked Facebook Page row opens the plans', (tester) async {
      _tallView(tester);
      final api = _Api(_basicMember());
      var plansOpened = 0;
      await tester.pumpWidget(_app(ConnectionsScreen(
          apiClient: api,
          openPlans: (_) async => plansOpened += 1,
          launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();
      await _tap(tester, _key('profile-platform-connect-FACEBOOK_REELS'));
      await _tap(tester, _key('connect-account-type-page'));
      expect(plansOpened, 1);
      expect(api.links, isEmpty);

      await _tap(tester, _key('profile-platform-connect-FACEBOOK_REELS'));
      await _tap(tester, _key('connect-account-type-group'));
      expect(_key('connect-account-type-reminder-page'), findsNothing);
      await _tap(tester, _key('connect-account-type-reminder-use'));
      expect(_key('reminder-channel-name-sheet'), findsOneWidget);
    });

    testWidgets('with the switch off the free plan sees the plans as before',
        (tester) async {
      _tallView(tester);
      await tester.pumpWidget(_app(ConnectionsScreen(
          apiClient: _Api(_basicMember(), enabled: false),
          openPlans: (_) async {},
          launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();
      expect(_key('profile-platform-plan-locked-action-INSTAGRAM_REELS'),
          findsOneWidget);
      expect(_key('profile-platform-connect-INSTAGRAM_REELS'), findsNothing);
      expect(_text('ใช้ได้เมื่อสมัครแพ็กเกจ'), findsNWidgets(2));
    });

    testWidgets('a connected reminder channel shows no lock', (tester) async {
      _tallView(tester);
      await tester.pumpWidget(_app(ConnectionsScreen(
          apiClient: _Api([
            ..._basicMember().take(3),
            const SocialConnectionResult(
                platform: 'FACEBOOK_REELS',
                connected: true,
                displayName: 'กลุ่มแม่ค้า',
                connectionId: 'rem-fb',
                deliveryMode: reminderDeliveryMode,
                accountKind: ReminderAccountKind.group),
          ]),
          openPlans: (_) async {},
          launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();
      expect(_key('reminder-channel-row-FACEBOOK_REELS'), findsOneWidget);
      expect(_key('profile-platform-plan-locked-FACEBOOK_REELS'), findsNothing);
      expect(_key('reminder-channel-remove-FACEBOOK_REELS'), findsOneWidget);
    });
  });

  group('channels page', () {
    testWidgets('adds an Instagram personal account as a reminder channel',
        (tester) async {
      _tallView(tester);
      final api = _Api(_nothingConnected());
      await tester.pumpWidget(_app(ConnectionsScreen(
          apiClient: api, launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();

      await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
      await _tap(tester, _key('connect-account-type-personal'));
      await _tap(tester, _key('connect-account-type-reminder-use'));
      expect(_key('reminder-channel-name-sheet'), findsOneWidget);
      await tester.enterText(
          _key('reminder-channel-name-field'), 'ร้านของฉัน');
      await _tap(tester, _key('reminder-channel-name-save'));

      expect(api.created.single,
          (platform: 'INSTAGRAM_REELS', name: 'ร้านของฉัน', kind: 'PERSONAL', set: null));
      expect(_key('reminder-channel-name-sheet'), findsNothing);
      expect(_key('reminder-channel-row-INSTAGRAM_REELS'), findsOneWidget);
      expect(find.text('ร้านของฉัน'), findsOneWidget);
      expect(_text('Instagram ส่วนตัว · แจ้งเตือนให้โพสต์เอง'), findsOneWidget);
      // No "connected" disconnect for a reminder channel.
      expect(_key('profile-platform-disconnect-INSTAGRAM_REELS'), findsNothing);
      expect(_key('reminder-channel-rename-INSTAGRAM_REELS'), findsOneWidget);
      expect(_key('reminder-channel-remove-INSTAGRAM_REELS'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the default name is not repeated under itself',
        (tester) async {
      _tallView(tester);
      final api = _Api(_nothingConnected());
      await tester.pumpWidget(_app(ConnectionsScreen(
          apiClient: api, launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();

      await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
      await _tap(tester, _key('connect-account-type-personal'));
      await _tap(tester, _key('connect-account-type-reminder-use'));
      // Keep the name the sheet starts with: the kind.
      await _tap(tester, _key('reminder-channel-name-save'));

      expect(api.created.single.name, 'Instagram ส่วนตัว');
      final row = _key('reminder-channel-row-INSTAGRAM_REELS');
      expect(find.descendant(of: row, matching: _text('Instagram ส่วนตัว')),
          findsOneWidget);
      expect(
          _plain(tester
              .widget<Text>(_key('reminder-channel-detail-INSTAGRAM_REELS'))
              .data!),
          'แจ้งเตือนให้โพสต์เอง');
      expect(_text('Instagram ส่วนตัว · แจ้งเตือนให้โพสต์เอง'), findsNothing);
    });

    testWidgets('renames and removes a reminder channel', (tester) async {
      _tallView(tester);
      final api = _Api(_withReminderGroup());
      await tester.pumpWidget(_app(ConnectionsScreen(
          apiClient: api, launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();
      expect(_text('กลุ่ม Facebook · แจ้งเตือนให้โพสต์เอง'), findsOneWidget);

      await _tap(tester, _key('reminder-channel-rename-FACEBOOK_REELS'));
      expect(
          tester
              .widget<TextField>(_key('reminder-channel-name-field'))
              .controller!
              .text,
          'กลุ่มแม่ค้าออนไลน์');
      await tester.enterText(_key('reminder-channel-name-field'), 'กลุ่มใหม่');
      await _tap(tester, _key('reminder-channel-name-save'));
      expect(api.renamed.single, (platform: 'FACEBOOK_REELS', name: 'กลุ่มใหม่'));
      expect(find.text('กลุ่มใหม่'), findsOneWidget);

      await _tap(tester, _key('reminder-channel-remove-FACEBOOK_REELS'));
      expect(_text('ลบช่องทางแจ้งเตือน กลุ่มใหม่?'), findsOneWidget);
      await _tap(tester, _key('reminder-channel-remove-cancel'));
      expect(api.disconnected, isEmpty);
      await _tap(tester, _key('reminder-channel-remove-FACEBOOK_REELS'));
      await _tap(tester, _key('reminder-channel-remove-confirm'));
      expect(api.disconnected, ['FACEBOOK_REELS']);
      expect(_key('reminder-channel-row-FACEBOOK_REELS'), findsNothing);
      expect(_key('profile-platform-connect-FACEBOOK_REELS'), findsOneWidget);
    });

    testWidgets(
        'a saved reminder channel stays while the switch is off, and no new '
        'one is offered', (tester) async {
      _tallView(tester);
      final api = _Api(_withReminderGroup(), enabled: false);
      await tester.pumpWidget(_app(ConnectionsScreen(
          apiClient: api, launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();
      expect(_key('reminder-channel-row-FACEBOOK_REELS'), findsOneWidget);

      await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
      await _tap(tester, _key('connect-account-type-personal'));
      expect(_key('connect-account-type-reminder-PERSONAL'), findsNothing);
    });

    testWidgets('an occupied slot is explained on the name sheet',
        (tester) async {
      _tallView(tester);
      final api = _Api(_nothingConnected())
        ..createError = const ApiException('occupied',
            statusCode: 409, code: 'SOCIAL_SLOT_OCCUPIED');
      await tester.pumpWidget(_app(ConnectionsScreen(
          apiClient: api, launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();
      await _tap(tester, _key('profile-platform-connect-FACEBOOK_REELS'));
      await _tap(tester, _key('connect-account-type-group'));
      await _tap(tester, _key('connect-account-type-reminder-use'));
      await _tap(tester, _key('reminder-channel-name-save'));
      expect(
          find.textContaining('บัญชีนี้เชื่อม Facebook แบบโพสต์อัตโนมัติไว้แล้ว'),
          findsOneWidget);
      expect(api.created, isEmpty);
    });

    group('website', () {
      setUp(() => PostDeeLayout.debugIsWebOverride = true);
      tearDown(() => PostDeeLayout.debugIsWebOverride = null);

      testWidgets('a reminder card says reminder and offers rename / remove',
          (tester) async {
        _tallView(tester, size: const Size(1440, 1200));
        await tester.pumpWidget(_app(ConnectionsScreen(
            apiClient: _Api(_withReminderGroup()), webLayout: true)));
        await tester.pumpAndSettle();
        final card = _key('web-channel-card-FACEBOOK_REELS');
        expect(
            find.descendant(of: card, matching: find.text('แจ้งเตือน')),
            findsOneWidget);
        expect(
            find.descendant(
                of: card,
                matching: _text('กลุ่ม Facebook · แจ้งเตือนให้โพสต์เอง')),
            findsOneWidget);
        expect(
            find.descendant(
                of: card,
                matching: _key('reminder-channel-rename-FACEBOOK_REELS')),
            findsOneWidget);
        expect(
            find.descendant(
                of: card,
                matching: _key('profile-platform-disconnect-FACEBOOK_REELS')),
            findsNothing);
      });

      testWidgets('a card with the default name says it once', (tester) async {
        _tallView(tester, size: const Size(1440, 1200));
        await tester.pumpWidget(_app(
            ConnectionsScreen(
                apiClient: _Api(const [
                  SocialConnectionResult(platform: 'TIKTOK', connected: false),
                  SocialConnectionResult(
                      platform: 'YOUTUBE_SHORTS', connected: false),
                  SocialConnectionResult(
                      platform: 'INSTAGRAM_REELS', connected: false),
                  SocialConnectionResult(
                      platform: 'FACEBOOK_REELS',
                      connected: true,
                      // Another case and a joiner still read as the default.
                      displayName: 'facebook   GROUP\u2060',
                      connectionId: 'rem-fb',
                      deliveryMode: reminderDeliveryMode,
                      accountKind: ReminderAccountKind.group),
                ]),
                webLayout: true),
            locale: const Locale('en')));
        await tester.pumpAndSettle();
        expect(
            _plain(tester
                .widget<Text>(_key('web-channel-detail-FACEBOOK_REELS'))
                .data!),
            'Reminds you to post');
      });
    });
  });
}
