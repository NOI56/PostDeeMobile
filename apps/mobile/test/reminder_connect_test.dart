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
//
// Since 2026-12-18 each kind is a platform of its own (INSTAGRAM_PERSONAL,
// FACEBOOK_PROFILE, FACEBOOK_GROUP) and an account set holds one of each:
// Instagram and Facebook with a kind added become a group with "เพิ่ม"
// while a kind is still free and one row per added kind.

Finder _key(String value) => find.byKey(ValueKey(value));

String _plain(String text) =>
    text.replaceAll(postDeeWordJoiner, '').replaceAll('\u00a0', ' ');

Finder _text(String value) => find.byWidgetPredicate(
    (widget) =>
        widget is Text &&
        _plain(widget.data ?? widget.textSpan?.toPlainText() ?? '') == value,
    description: 'text "$value"');

String _textOf(WidgetTester tester, String key) =>
    _plain(tester.widget<Text>(_key(key)).data!);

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

/// A reminder platform's entry, as the server lists it for an app that
/// names it: connected or not, always with its delivery mode and kind.
SocialConnectionResult _kind(String platform, {String? name}) =>
    SocialConnectionResult(
        platform: platform,
        connected: name != null,
        displayName: name,
        connectionId: name == null ? null : 'rem-$platform',
        deliveryMode: reminderDeliveryMode,
        accountKind: ReminderAccountKind.fromPlatform(platform));

/// The three reminder platforms, after the automatic ones.
List<SocialConnectionResult> _kinds(
        {String? personal, String? profile, String? group}) =>
    [
      _kind('INSTAGRAM_PERSONAL', name: personal),
      _kind('FACEBOOK_PROFILE', name: profile),
      _kind('FACEBOOK_GROUP', name: group),
    ];

class _Api extends PostDeeApiClient {
  _Api(this.connections, {this.enabled = true, this.sets});

  /// The legacy list, or the first set's connections when [sets] is set.
  List<SocialConnectionResult> connections;
  bool enabled;

  /// Each account set's connections, set 1 first.
  List<List<SocialConnectionResult>>? sets;
  Object? createError;

  /// Runs before [createError] is thrown: another device added the kind.
  void Function()? beforeCreateError;
  var loads = 0;
  final created = <({String platform, String name, int? set})>[];
  final renamed = <({String platform, String name, int? set})>[];
  final disconnected = <({String platform, String? connectionId})>[];
  final links = <String>[];

  @override
  Future<SocialConnectLinkResult> createSocialConnectionLink(String platform,
      {String? returnTarget, int? setNumber}) async {
    links.add(platform);
    throw const ApiException('offline');
  }

  SocialConnectionList get _list {
    final sets = this.sets;
    if (sets == null) {
      return SocialConnectionList(connections,
          reminderChannelsEnabled: enabled);
    }
    return SocialConnectionList(
      sets.first,
      multiAccountEnabled: true,
      accountSetLimit: sets.length,
      accountSetMax: sets.length,
      accountSets: [
        for (var index = 0; index < sets.length; index++)
          SocialAccountSet(
              setNumber: index + 1,
              primary: index == 0,
              connections: sets[index]),
      ],
      reminderChannelsEnabled: enabled,
    );
  }

  /// Replaces [platform]'s entry in set [set] (or the legacy list).
  void _put(int? set, String platform, SocialConnectionResult entry) {
    List<SocialConnectionResult> replace(List<SocialConnectionResult> list) =>
        list.any((connection) => connection.platform == platform)
            ? [
                for (final connection in list)
                  connection.platform == platform ? entry : connection,
              ]
            : [...list, entry];
    final sets = this.sets;
    if (sets == null) {
      connections = replace(connections);
    } else {
      final index = (set ?? 1) - 1;
      sets[index] = replace(sets[index]);
    }
  }

  SocialConnectionResult? _entry(int? set, String platform) {
    final list = sets == null ? connections : sets![(set ?? 1) - 1];
    for (final connection in list) {
      if (connection.platform == platform) return connection;
    }
    return null;
  }

  @override
  Future<List<SocialConnectionResult>> listSocialConnections() async {
    loads += 1;
    return _list;
  }

  @override
  Future<List<SocialConnectionResult>> refreshSocialConnections() async {
    loads += 1;
    return _list;
  }

  @override
  Future<ReminderChannelSaveResult> createReminderChannel(String platform,
      {required String displayName, int? setNumber}) async {
    final error = createError;
    if (error != null) {
      beforeCreateError?.call();
      throw error;
    }
    created.add((platform: platform, name: displayName, set: setNumber));
    _put(setNumber, platform, _kind(platform, name: displayName));
    return ReminderChannelSaveResult(connections: _list);
  }

  @override
  Future<ReminderChannelSaveResult> updateReminderChannel(String platform,
      {required String displayName, int? setNumber}) async {
    renamed.add((platform: platform, name: displayName, set: setNumber));
    _put(setNumber, platform, _kind(platform, name: displayName));
    return ReminderChannelSaveResult(connections: _list);
  }

  @override
  Future<void> disconnectSocialConnection(String platform,
      {String? connectionId}) async {
    disconnected.add((platform: platform, connectionId: connectionId));
    final sets = this.sets;
    final set = sets == null
        ? null
        : sets.indexWhere((list) => list.any((connection) =>
                connection.platform == platform &&
                connection.connectionId == connectionId)) +
            1;
    final old = _entry(set, platform);
    _put(
        set,
        platform,
        old?.deliveryMode == reminderDeliveryMode
            ? _kind(platform)
            : SocialConnectionResult(platform: platform, connected: false));
  }

  @override
  Future<ExtraAccountSetsStatus> loadExtraAccountSets() async =>
      throw const ApiException('offline');

  @override
  Future<SubscriptionStatusResult> loadCurrentSubscription() async =>
      throw const ApiException('offline');
}

List<SocialConnectionResult> _nothingConnected() => [
      const SocialConnectionResult(platform: 'TIKTOK', connected: false),
      const SocialConnectionResult(
          platform: 'YOUTUBE_SHORTS', connected: false),
      const SocialConnectionResult(
          platform: 'INSTAGRAM_REELS', connected: false),
      const SocialConnectionResult(
          platform: 'FACEBOOK_REELS', connected: false),
      ..._kinds(),
    ];

List<SocialConnectionResult> _withReminderGroup() => [
      const SocialConnectionResult(platform: 'TIKTOK', connected: false),
      const SocialConnectionResult(
          platform: 'YOUTUBE_SHORTS', connected: false),
      const SocialConnectionResult(
          platform: 'INSTAGRAM_REELS', connected: false),
      const SocialConnectionResult(
          platform: 'FACEBOOK_REELS', connected: false),
      ..._kinds(group: 'กลุ่มแม่ค้าออนไลน์'),
    ];

/// Every kind of Instagram and Facebook in one set.
List<SocialConnectionResult> _everyKind() => [
      const SocialConnectionResult(platform: 'TIKTOK', connected: false),
      const SocialConnectionResult(
          platform: 'YOUTUBE_SHORTS', connected: false),
      const SocialConnectionResult(
          platform: 'INSTAGRAM_REELS',
          connected: true,
          displayName: '@shop.ig',
          connectionId: 'ig-1'),
      const SocialConnectionResult(
          platform: 'FACEBOOK_REELS',
          connected: true,
          displayName: 'My Shop',
          connectionId: 'fb-1'),
      ..._kinds(
          personal: 'ร้านของฉัน', profile: 'โปรไฟล์ของฉัน', group: 'กลุ่มขายของ'),
    ];

/// A free-plan member: Instagram and Facebook are locked for automatic
/// posting and not connected.
List<SocialConnectionResult> _basicMember({String? group}) => [
      const SocialConnectionResult(
          platform: 'TIKTOK',
          connected: true,
          displayName: '@shop',
          connectionId: 'tt-1'),
      const SocialConnectionResult(
          platform: 'YOUTUBE_SHORTS', connected: false),
      const SocialConnectionResult(
          platform: 'INSTAGRAM_REELS', connected: false, planLocked: true),
      const SocialConnectionResult(
          platform: 'FACEBOOK_REELS', connected: false, planLocked: true),
      ..._kinds(group: group),
    ];

void _expectKindOrder(WidgetTester tester, List<String> kinds) {
  double top(String kind) =>
      tester.getTopLeft(_key('connect-account-type-$kind')).dy;
  for (var i = 1; i < kinds.length; i++) {
    expect(top(kinds[i - 1]), lessThan(top(kinds[i])),
        reason: '${kinds[i - 1]} should appear before ${kinds[i]} on every plan');
  }
}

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
      _expectKindOrder(tester, ['professional', 'personal']);
      expect(_text('โพสต์อัตโนมัติไม่ได้ แต่ PostDee เตือนให้โพสต์ได้'),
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

    testWidgets(
        'switching to professional from the reminder page stays in the sheet '
        'and Back returns to the reminder page (2026-12-21)', (tester) async {
      _tallView(tester);
      await tester.pumpWidget(_app(const _SheetHost(
          platform: SocialPlatform.instagramReels, offersReminder: true)));
      await _tap(tester, _key('open'));
      await _tap(tester, _key('connect-account-type-personal'));
      await _tap(tester, _key('connect-account-type-reminder-switch'));
      expect(_key('instagram-pro-guide'), findsNothing);
      expect(_key('connect-account-type-pro-steps'), findsOneWidget);
      await _tap(tester, _key('instagram-pro-guide-back'));
      expect(_key('connect-account-type-reminder-PERSONAL'), findsOneWidget);
      await _tap(tester, _key('connect-account-type-reminder-switch'));
      await _tap(tester, _key('instagram-pro-guide-connect'));
      expect(_results(tester), [ConnectAccountType.professional]);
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
        _expectKindOrder(tester, ['page', 'profile', 'group']);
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

    testWidgets('a kind already in the account is explained and the sheet '
        'stays open', (tester) async {
      _tallView(tester);
      await tester.pumpWidget(_app(Scaffold(
          body: ReminderChannelNameSheet(
              kind: ReminderAccountKind.group,
              save: (_) async => throw const ApiException('occupied',
                  statusCode: 409, code: 'SOCIAL_SLOT_OCCUPIED')))));
      await tester.pumpAndSettle();
      await _tap(tester, _key('reminder-channel-name-save'));
      expect(
          _text('บัญชีนี้มี กลุ่ม Facebook แล้ว แต่ละบัญชีเพิ่มได้อย่างละ 1 '
              'ถ้าต้องการเพิ่มอีก ใช้บัญชีอื่น'),
          findsOneWidget);
      expect(_key('reminder-channel-name-sheet'), findsOneWidget);
    });

    testWidgets('a kind already in the account, in English', (tester) async {
      _tallView(tester);
      await tester.pumpWidget(_app(
          Scaffold(
              body: ReminderChannelNameSheet(
                  kind: ReminderAccountKind.personal,
                  save: (_) async => throw const ApiException('occupied',
                      statusCode: 409, code: 'SOCIAL_SLOT_OCCUPIED'))),
          locale: const Locale('en')));
      await tester.pumpAndSettle();
      await _tap(tester, _key('reminder-channel-name-save'));
      expect(
          _text('Instagram personal account is already in this account. '
              'Each account can have one of each. To add another, use '
              'another account.'),
          findsOneWidget);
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
      expect(_text('แพ็กเกจฟรีใช้การแจ้งเตือนให้โพสต์ได้ ส่วนโพสต์อัตโนมัติต้องสมัครแพ็กเกจ'),
          findsNWidgets(2));
      expect(_key('profile-platform-plan-locked-action-INSTAGRAM_REELS'),
          findsNothing);
      await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
      expect(_key('connect-account-type-free-plan'), findsOneWidget);
      _expectKindOrder(tester, ['professional', 'personal']);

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
      expect(api.created.single.platform, 'INSTAGRAM_PERSONAL');
      expect(api.links, isEmpty);
      expect(_key('reminder-channel-row-INSTAGRAM_PERSONAL'), findsOneWidget);
      // A reminder channel is never locked.
      expect(_key('profile-platform-plan-locked-INSTAGRAM_PERSONAL'),
          findsNothing);

      // The professional account can still be added, and still leads to
      // the plans.
      await _tap(tester, _key('profile-platform-add-INSTAGRAM_REELS'));
      expect(
          find.descendant(
              of: _key('connect-account-type-personal'),
              matching: _text('เพิ่มแล้ว · Instagram ส่วนตัว')),
          findsOneWidget);
      await _tap(tester, _key('connect-account-type-professional'));
      expect(plansOpened, 2);
      expect(api.links, isEmpty);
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
      _expectKindOrder(tester, ['page', 'profile', 'group']);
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

    testWidgets('a saved reminder channel shows no lock', (tester) async {
      _tallView(tester);
      await tester.pumpWidget(_app(ConnectionsScreen(
          apiClient: _Api(_basicMember(group: 'กลุ่มแม่ค้า')),
          openPlans: (_) async {},
          launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();
      expect(_key('reminder-channel-row-FACEBOOK_GROUP'), findsOneWidget);
      expect(_key('profile-platform-plan-locked-FACEBOOK_REELS'), findsNothing);
      expect(_key('profile-platform-plan-locked-FACEBOOK_GROUP'), findsNothing);
      expect(_key('reminder-channel-remove-FACEBOOK_GROUP'), findsOneWidget);
      // The Page (to the plans) and the profile are still free.
      expect(_key('profile-platform-add-FACEBOOK_REELS'), findsOneWidget);
      // The phone keeps its filled Add; only the website outlines it.
      expect(tester.widget(_key('profile-platform-add-FACEBOOK_REELS')),
          isA<FilledButton>());
    });

    testWidgets(
        'with the switch off, a saved reminder channel keeps its group and '
        'the locked Page offers the plans', (tester) async {
      _tallView(tester);
      await tester.pumpWidget(_app(ConnectionsScreen(
          apiClient: _Api(_basicMember(group: 'กลุ่มแม่ค้า'), enabled: false),
          openPlans: (_) async {},
          launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();
      expect(_key('reminder-channel-row-FACEBOOK_GROUP'), findsOneWidget);
      expect(_key('profile-platform-add-FACEBOOK_REELS'), findsNothing);
      expect(_key('profile-platform-plan-locked-action-FACEBOOK_REELS'),
          findsOneWidget);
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
      // Nothing added: one row with Connect, as before.
      expect(_key('profile-platform-group-INSTAGRAM_REELS'), findsNothing);

      await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
      await _tap(tester, _key('connect-account-type-personal'));
      await _tap(tester, _key('connect-account-type-reminder-use'));
      expect(_key('reminder-channel-name-sheet'), findsOneWidget);
      await tester.enterText(
          _key('reminder-channel-name-field'), 'ร้านของฉัน');
      await _tap(tester, _key('reminder-channel-name-save'));

      // The kind's own platform, never the brand.
      expect(api.created.single,
          (platform: 'INSTAGRAM_PERSONAL', name: 'ร้านของฉัน', set: null));
      expect(_key('reminder-channel-name-sheet'), findsNothing);
      final group = _key('profile-platform-group-INSTAGRAM_REELS');
      expect(group, findsOneWidget);
      expect(find.descendant(of: group, matching: _text('Instagram')),
          findsOneWidget);
      expect(_textOf(tester, 'reminder-channel-title-INSTAGRAM_PERSONAL'),
          'ส่วนตัว · ร้านของฉัน');
      expect(_textOf(tester, 'reminder-channel-detail-INSTAGRAM_PERSONAL'),
          'แจ้งเตือนให้โพสต์เอง');
      // The professional account is still free.
      expect(_key('profile-platform-add-INSTAGRAM_REELS'), findsOneWidget);
      expect(_key('profile-platform-connect-INSTAGRAM_REELS'), findsNothing);
      // No "connected" disconnect for a reminder channel.
      expect(_key('profile-platform-disconnect-INSTAGRAM_REELS'), findsNothing);
      expect(_key('reminder-channel-rename-INSTAGRAM_PERSONAL'), findsOneWidget);
      expect(_key('reminder-channel-remove-INSTAGRAM_PERSONAL'), findsOneWidget);
      // Instagram counts once, by brand.
      expect(_text('เชื่อมต่อแล้ว 1/4 ช่องทาง'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the default name is not repeated beside its kind',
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
      expect(_textOf(tester, 'reminder-channel-title-INSTAGRAM_PERSONAL'),
          'ส่วนตัว');
      expect(_text('ส่วนตัว · Instagram ส่วนตัว'), findsNothing);
    });

    testWidgets('renames and removes a reminder channel by its kind',
        (tester) async {
      _tallView(tester);
      final api = _Api(_withReminderGroup());
      await tester.pumpWidget(_app(ConnectionsScreen(
          apiClient: api, launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();
      expect(_textOf(tester, 'reminder-channel-title-FACEBOOK_GROUP'),
          'กลุ่มแม่ค้าออนไลน์');

      await _tap(tester, _key('reminder-channel-rename-FACEBOOK_GROUP'));
      expect(
          tester
              .widget<TextField>(_key('reminder-channel-name-field'))
              .controller!
              .text,
          'กลุ่มแม่ค้าออนไลน์');
      await tester.enterText(_key('reminder-channel-name-field'), 'กลุ่มใหม่');
      await _tap(tester, _key('reminder-channel-name-save'));
      expect(api.renamed.single,
          (platform: 'FACEBOOK_GROUP', name: 'กลุ่มใหม่', set: null));
      expect(_textOf(tester, 'reminder-channel-title-FACEBOOK_GROUP'),
          'กลุ่มใหม่');

      await _tap(tester, _key('reminder-channel-remove-FACEBOOK_GROUP'));
      expect(_text('ลบช่องทางแจ้งเตือน กลุ่มใหม่?'), findsOneWidget);
      await _tap(tester, _key('reminder-channel-remove-cancel'));
      expect(api.disconnected, isEmpty);
      await _tap(tester, _key('reminder-channel-remove-FACEBOOK_GROUP'));
      await _tap(tester, _key('reminder-channel-remove-confirm'));
      expect(api.disconnected.single.platform, 'FACEBOOK_GROUP');
      // Nothing left: the one row with Connect again.
      expect(_key('reminder-channel-row-FACEBOOK_GROUP'), findsNothing);
      expect(_key('profile-platform-group-FACEBOOK_REELS'), findsNothing);
      expect(_key('profile-platform-connect-FACEBOOK_REELS'), findsOneWidget);
    });

    testWidgets(
        'every kind added: one row per kind under its brand and no Add',
        (tester) async {
      _tallView(tester, size: const Size(420, 2200));
      await tester.pumpWidget(_app(ConnectionsScreen(
          apiClient: _Api(_everyKind()), launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();
      final instagram = _key('profile-platform-group-INSTAGRAM_REELS');
      final facebook = _key('profile-platform-group-FACEBOOK_REELS');
      expect(_key('profile-platform-add-INSTAGRAM_REELS'), findsNothing);
      expect(_key('profile-platform-add-FACEBOOK_REELS'), findsNothing);
      expect(_textOf(tester, 'profile-platform-kind-title-INSTAGRAM_REELS'),
          'มืออาชีพ · @shop.ig');
      expect(_textOf(tester, 'profile-platform-kind-title-FACEBOOK_REELS'),
          'เพจ · My Shop');
      expect(_textOf(tester, 'reminder-channel-title-FACEBOOK_PROFILE'),
          'โปรไฟล์ส่วนตัว · โปรไฟล์ของฉัน');
      expect(_textOf(tester, 'reminder-channel-title-FACEBOOK_GROUP'),
          'กลุ่มขายของ');
      // The automatic account keeps its disconnect, inside its group.
      expect(
          find.descendant(
              of: instagram,
              matching: _key('profile-platform-disconnect-INSTAGRAM_REELS')),
          findsOneWidget);
      expect(
          find.descendant(
              of: facebook,
              matching: _key('reminder-channel-remove-FACEBOOK_PROFILE')),
          findsOneWidget);
      // The kinds sit in the order of the account type sheet.
      expect(
          tester.getTopLeft(_key('profile-platform-kind-row-FACEBOOK_REELS')).dy,
          lessThan(tester
              .getTopLeft(_key('reminder-channel-row-FACEBOOK_PROFILE'))
              .dy));
      expect(
          tester.getTopLeft(_key('reminder-channel-row-FACEBOOK_PROFILE')).dy,
          lessThan(tester
              .getTopLeft(_key('reminder-channel-row-FACEBOOK_GROUP'))
              .dy));
      // TikTok and YouTube keep their one row.
      expect(_key('profile-platform-connect-TIKTOK'), findsOneWidget);
      expect(_key('profile-platform-group-TIKTOK'), findsNothing);
      // Counted by brand: Instagram and Facebook once each.
      expect(_text('เชื่อมต่อแล้ว 2/4 ช่องทาง'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'Add beside a connected professional account opens the sheet with it '
        'marked, and adds the personal account', (tester) async {
      _tallView(tester);
      final api = _Api([
        const SocialConnectionResult(platform: 'TIKTOK', connected: false),
        const SocialConnectionResult(
            platform: 'YOUTUBE_SHORTS', connected: false),
        const SocialConnectionResult(
            platform: 'INSTAGRAM_REELS',
            connected: true,
            displayName: '@shop.ig',
            connectionId: 'ig-1'),
        const SocialConnectionResult(
            platform: 'FACEBOOK_REELS', connected: false),
        ..._kinds(),
      ]);
      await tester.pumpWidget(_app(ConnectionsScreen(
          apiClient: api, launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();
      expect(_key('profile-platform-group-INSTAGRAM_REELS'), findsOneWidget);
      await _tap(tester, _key('profile-platform-add-INSTAGRAM_REELS'));
      expect(
          find.descendant(
              of: _key('connect-account-type-professional'),
              matching: _text('เพิ่มแล้ว · @shop.ig')),
          findsOneWidget);
      expect(_key('connect-account-type-one-each'), findsOneWidget);
      // The added professional account does nothing.
      await _tap(tester, _key('connect-account-type-professional'));
      expect(_key('connect-account-type-sheet'), findsOneWidget);
      expect(api.links, isEmpty);

      await _tap(tester, _key('connect-account-type-personal'));
      await _tap(tester, _key('connect-account-type-reminder-use'));
      await _tap(tester, _key('reminder-channel-name-save'));
      expect(api.created.single.platform, 'INSTAGRAM_PERSONAL');
      // Both Instagram kinds are in: no Add.
      expect(_key('profile-platform-add-INSTAGRAM_REELS'), findsNothing);
      expect(_key('reminder-channel-row-INSTAGRAM_PERSONAL'), findsOneWidget);
      expect(_key('profile-platform-kind-row-INSTAGRAM_REELS'), findsOneWidget);
    });

    testWidgets(
        'without reminder channels a connected account keeps its one row',
        (tester) async {
      _tallView(tester);
      await tester.pumpWidget(_app(ConnectionsScreen(
          apiClient: _Api([
            const SocialConnectionResult(platform: 'TIKTOK', connected: false),
            const SocialConnectionResult(
                platform: 'YOUTUBE_SHORTS', connected: false),
            const SocialConnectionResult(
                platform: 'INSTAGRAM_REELS',
                connected: true,
                displayName: '@shop.ig',
                connectionId: 'ig-1'),
            const SocialConnectionResult(
                platform: 'FACEBOOK_REELS', connected: false),
          ], enabled: false),
          launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();
      expect(_key('profile-platform-group-INSTAGRAM_REELS'), findsNothing);
      expect(_key('profile-platform-add-INSTAGRAM_REELS'), findsNothing);
      expect(_key('profile-platform-disconnect-INSTAGRAM_REELS'), findsOneWidget);
    });

    testWidgets(
        'a saved reminder channel stays while the switch is off, and no new '
        'one is offered', (tester) async {
      _tallView(tester);
      final api = _Api(_withReminderGroup(), enabled: false);
      await tester.pumpWidget(_app(ConnectionsScreen(
          apiClient: api, launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();
      expect(_key('reminder-channel-row-FACEBOOK_GROUP'), findsOneWidget);

      // The Page can still be added; the sheet offers no reminder channel.
      await _tap(tester, _key('profile-platform-add-FACEBOOK_REELS'));
      expect(
          find.descendant(
              of: _key('connect-account-type-group'),
              matching: _text('เพิ่มแล้ว · กลุ่มแม่ค้าออนไลน์')),
          findsOneWidget);
      await _tap(tester, _key('connect-account-type-profile'));
      expect(_key('connect-account-type-reminder-PROFILE'), findsNothing);
      expect(_key('connect-account-type-page-only'), findsOneWidget);
      await _tap(tester, _key('connect-account-type-page-only-back'));
      await _tap(tester, _key('connect-account-type-close'));

      await _tap(tester, _key('profile-platform-connect-INSTAGRAM_REELS'));
      await _tap(tester, _key('connect-account-type-personal'));
      expect(_key('connect-account-type-reminder-PERSONAL'), findsNothing);
    });

    testWidgets(
        'a kind added meanwhile is explained on the name sheet and the list '
        'reloads', (tester) async {
      _tallView(tester);
      final api = _Api(_nothingConnected());
      api
        ..createError = const ApiException('occupied',
            statusCode: 409, code: 'SOCIAL_SLOT_OCCUPIED')
        // Another phone added the group in the meantime.
        ..beforeCreateError =
            () => api._put(null, 'FACEBOOK_GROUP', _kind('FACEBOOK_GROUP',
                name: 'กลุ่มจากอีกเครื่อง'));
      await tester.pumpWidget(_app(ConnectionsScreen(
          apiClient: api, launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();
      final loads = api.loads;
      await _tap(tester, _key('profile-platform-connect-FACEBOOK_REELS'));
      await _tap(tester, _key('connect-account-type-group'));
      await _tap(tester, _key('connect-account-type-reminder-use'));
      await _tap(tester, _key('reminder-channel-name-save'));
      expect(
          _text('บัญชีนี้มี กลุ่ม Facebook แล้ว แต่ละบัญชีเพิ่มได้อย่างละ 1 '
              'ถ้าต้องการเพิ่มอีก ใช้บัญชีอื่น'),
          findsOneWidget);
      expect(api.created, isEmpty);
      expect(api.loads, greaterThan(loads));
      // The page behind the sheet already shows the group.
      expect(_key('reminder-channel-row-FACEBOOK_GROUP'), findsOneWidget);
    });

    testWidgets('account set 2 has its own kinds', (tester) async {
      _tallView(tester);
      final api = _Api(const [], sets: [
        _withReminderGroup(),
        _nothingConnected(),
      ]);
      await tester.pumpWidget(_app(ConnectionsScreen(
          apiClient: api, launchConnectUrl: (_) async => true)));
      await tester.pumpAndSettle();
      expect(_key('reminder-channel-row-FACEBOOK_GROUP'), findsOneWidget);

      await _tap(tester, _key('profile-account-set-selector'));
      await _tap(tester, _key('profile-account-set-2'));
      // Set 2 has no Facebook kind yet: one row with Connect.
      expect(_key('reminder-channel-row-FACEBOOK_GROUP'), findsNothing);
      expect(_key('profile-platform-connect-FACEBOOK_REELS'), findsOneWidget);

      await _tap(tester, _key('profile-platform-connect-FACEBOOK_REELS'));
      // Set 1's group is not set 2's.
      expect(
          find.descendant(
              of: _key('connect-account-type-group'),
              matching: _text('เพิ่มแล้ว · กลุ่มแม่ค้าออนไลน์')),
          findsNothing);
      await _tap(tester, _key('connect-account-type-group'));
      await _tap(tester, _key('connect-account-type-reminder-use'));
      await tester.enterText(_key('reminder-channel-name-field'), 'กลุ่มที่สอง');
      await _tap(tester, _key('reminder-channel-name-save'));
      expect(api.created.single,
          (platform: 'FACEBOOK_GROUP', name: 'กลุ่มที่สอง', set: 2));
      expect(_textOf(tester, 'reminder-channel-title-FACEBOOK_GROUP'),
          'กลุ่มที่สอง');
      expect(api.sets![0].firstWhere((c) => c.platform == 'FACEBOOK_GROUP')
          .displayName, 'กลุ่มแม่ค้าออนไลน์');
    });

    group('website', () {
      setUp(() => PostDeeLayout.debugIsWebOverride = true);
      tearDown(() => PostDeeLayout.debugIsWebOverride = null);

      testWidgets(
          'a brand card lists its reminder kind with rename / remove and '
          'offers Add', (tester) async {
        _tallView(tester, size: const Size(1440, 1200));
        await tester.pumpWidget(_app(ConnectionsScreen(
            apiClient: _Api(_withReminderGroup()), webLayout: true)));
        await tester.pumpAndSettle();
        final card = _key('web-channel-card-FACEBOOK_REELS');
        expect(
            find.descendant(
                of: card, matching: _key('web-channel-status-FACEBOOK_GROUP')),
            findsOneWidget);
        expect(
            find.descendant(of: card, matching: find.text('แจ้งเตือน')),
            findsOneWidget);
        expect(_textOf(tester, 'web-channel-account-FACEBOOK_GROUP'),
            'กลุ่มแม่ค้าออนไลน์');
        expect(_textOf(tester, 'web-channel-detail-FACEBOOK_GROUP'),
            'แจ้งเตือนให้โพสต์เอง');
        expect(
            find.descendant(
                of: card,
                matching: _key('reminder-channel-rename-FACEBOOK_GROUP')),
            findsOneWidget);
        expect(
            find.descendant(
                of: card,
                matching: _key('profile-platform-disconnect-FACEBOOK_REELS')),
            findsNothing);
        expect(
            find.descendant(
                of: card, matching: _key('profile-platform-add-FACEBOOK_REELS')),
            findsOneWidget);
        // Instagram has nothing added: its card is as before.
        expect(_key('profile-platform-connect-INSTAGRAM_REELS'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets(
          "a brand card's Add is outlined on the website, so the page keeps "
          'one filled button', (tester) async {
        _tallView(tester, size: const Size(1440, 1200));
        await tester.pumpWidget(_app(ConnectionsScreen(
            apiClient: _Api(_withReminderGroup()), webLayout: true)));
        await tester.pumpAndSettle();
        final add = _key('profile-platform-add-FACEBOOK_REELS');
        expect(add, findsOneWidget);
        expect(tester.widget(add), isA<OutlinedButton>());
        expect(
            find.descendant(
                of: _key('web-channel-card-FACEBOOK_REELS'),
                matching: find.byType(FilledButton)),
            findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('every kind added: no Add on the card', (tester) async {
        _tallView(tester, size: const Size(1440, 1600));
        await tester.pumpWidget(_app(ConnectionsScreen(
            apiClient: _Api(_everyKind()), webLayout: true)));
        await tester.pumpAndSettle();
        expect(_key('profile-platform-add-INSTAGRAM_REELS'), findsNothing);
        expect(_key('profile-platform-add-FACEBOOK_REELS'), findsNothing);
        final instagram = _key('web-channel-card-INSTAGRAM_REELS');
        expect(_textOf(tester, 'web-channel-account-INSTAGRAM_REELS'),
            'มืออาชีพ · @shop.ig');
        expect(
            find.descendant(
                of: instagram,
                matching: _key('profile-platform-disconnect-INSTAGRAM_REELS')),
            findsOneWidget);
        expect(
            find.descendant(
                of: instagram,
                matching: _key('reminder-channel-remove-INSTAGRAM_PERSONAL')),
            findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a kind with the default name says it once', (tester) async {
        _tallView(tester, size: const Size(1440, 1200));
        await tester.pumpWidget(_app(
            ConnectionsScreen(
                apiClient: _Api([
                  const SocialConnectionResult(
                      platform: 'TIKTOK', connected: false),
                  const SocialConnectionResult(
                      platform: 'YOUTUBE_SHORTS', connected: false),
                  const SocialConnectionResult(
                      platform: 'INSTAGRAM_REELS', connected: false),
                  const SocialConnectionResult(
                      platform: 'FACEBOOK_REELS', connected: false),
                  // Another case and a joiner still read as the default.
                  ..._kinds(group: 'facebook   GROUP⁠'),
                ]),
                webLayout: true),
            locale: const Locale('en')));
        await tester.pumpAndSettle();
        expect(_textOf(tester, 'web-channel-account-FACEBOOK_GROUP'), 'Group');
        expect(_textOf(tester, 'web-channel-detail-FACEBOOK_GROUP'),
            'Reminds you to post');
      });
    });
  });
}
