import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/tiktok_publishing_settings_sheet.dart';

// The TikTok sheet may open with account details read moments earlier, so the
// member can choose at once. Save still waits for this opening's own lookup.

const _save = ValueKey('uploader-platform-settings-save');
// The draft/Direct chooser was removed (owner decision 2026-12-15); this key
// is only checked to be absent.
const _direct = ValueKey('uploader-tiktok-mode-direct');
const _privacy = ValueKey('uploader-tiktok-privacy');
const _music = ValueKey('uploader-tiktok-music-consent');
const _changed = ValueKey('uploader-tiktok-options-changed');
const _waiting = 'รอข้อมูลบัญชี TikTok ล่าสุดก่อนตั้งค่าโพสต์ตรง';

TikTokPublishingOptionsResult _options({
  String nickname = 'ร้านของฉัน',
  List<TikTokPrivacyLevel> privacy = TikTokPrivacyLevel.values,
  bool commentDisabled = false,
}) =>
    TikTokPublishingOptionsResult(
      connectionId: 'fake-connection',
      creatorInfoRevision: 'a' * 64,
      creatorInfo: TikTokCreatorInfo(
        creatorAvatarUrl: '',
        creatorUsername: 'fake_creator',
        creatorNickname: nickname,
        privacyLevelOptions: privacy,
        commentDisabled: commentDisabled,
        duetDisabled: true,
        stitchDisabled: false,
        maxVideoPostDurationSec: 600,
      ),
    );

Widget _app(Widget home, {Locale locale = const Locale('th')}) => MaterialApp(
      locale: locale,
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!),
      home: Scaffold(body: home),
    );

Widget _launcher(WidgetBuilder builder,
        {ValueChanged<TikTokSettingsSelection?>? onResult}) =>
    Builder(
        builder: (context) => TextButton(
            onPressed: () async {
              final result =
                  await showModalBottomSheet<TikTokSettingsSelection>(
                      context: context,
                      isScrollControlled: true,
                      useSafeArea: true,
                      builder: builder);
              onResult?.call(result);
            },
            child: const Text('Open settings')));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _choosePrivacy(WidgetTester tester, String label) async {
  await _tap(tester, find.byKey(_privacy));
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

bool _checked(WidgetTester tester, Key key) =>
    tester.widget<CheckboxListTile>(find.byKey(key)).value!;

VoidCallback? _saveAction(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byKey(_save)).onPressed;

void main() {
  testWidgets(
      'recent account details show Direct choices at once; Save waits for the latest',
      (tester) async {
    final pending = Completer<TikTokPublishingOptionsResult>();
    final latest = _options();
    final results = <TikTokSettingsSelection?>[];
    var calls = 0;
    await tester.pumpWidget(_app(_launcher(
        (_) => TikTokPublishingSettingsSheet(
            directPostAvailable: true,
            initialSettings: const PlatformPublishSettings(
                tiktokPublishMode: TikTokPublishMode.directPost),
            recentOptions: _options(),
            loadOptions: () {
              calls++;
              return pending.future;
            },
            isCurrent: () => true),
        onResult: results.add)));
    await _tap(tester, find.text('Open settings'));

    // The choices are on screen before the latest lookup answers.
    expect(calls, 1);
    expect(find.byKey(_privacy), findsOneWidget);
    expect(find.text('ร้านของฉัน'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    await _choosePrivacy(tester, 'เฉพาะฉัน');
    await _tap(tester, find.byKey(_music));
    expect(_saveAction(tester), isNull,
        reason: 'Recent details are for choosing; Save needs the latest');
    expect(find.text(_waiting), findsOneWidget);

    pending.complete(latest);
    await tester.pumpAndSettle();
    expect(_checked(tester, _music), isTrue,
        reason: 'Unchanged details keep the member\'s confirmation');
    expect(find.byKey(_changed), findsNothing);
    expect(find.text(_waiting), findsNothing);
    expect(_saveAction(tester), isNotNull);

    await _tap(tester, find.byKey(_save));
    final selection = results.single!;
    expect(identical(selection.options, latest), isTrue);
    expect(selection.settings.tiktokCreatorInfoRevision,
        latest.creatorInfoRevision);
    expect(selection.settings.tiktokPrivacyLevel, TikTokPrivacyLevel.selfOnly);
    expect(selection.settings.tiktokMusicUsageConfirmed, isTrue);
    expect(calls, 1);
  });

  testWidgets(
      'changed latest details reset affected choices and confirmations with a notice',
      (tester) async {
    final pending = Completer<TikTokPublishingOptionsResult>();
    await tester.pumpWidget(_app(_launcher((_) => TikTokPublishingSettingsSheet(
        directPostAvailable: true,
        initialSettings: const PlatformPublishSettings(
            tiktokPublishMode: TikTokPublishMode.directPost),
        recentOptions: _options(),
        loadOptions: () => pending.future,
        isCurrent: () => true))));
    await _tap(tester, find.text('Open settings'));
    await _choosePrivacy(tester, 'ทุกคน');
    await _tap(tester, find.byKey(const ValueKey('uploader-tiktok-allow-comment')));
    await _tap(tester, find.byKey(_music));
    expect(_checked(tester, _music), isTrue);

    pending.complete(_options(
        privacy: const [
          TikTokPrivacyLevel.followerOfCreator,
          TikTokPrivacyLevel.selfOnly
        ],
        commentDisabled: true));
    await tester.pumpAndSettle();

    final privacy = tester.widget<DropdownButtonFormField<TikTokPrivacyLevel>>(
        find.byKey(_privacy));
    expect(privacy.initialValue, isNull);
    final comment = tester.widget<CheckboxListTile>(
        find.byKey(const ValueKey('uploader-tiktok-allow-comment')));
    expect(comment.value, isFalse);
    expect(comment.onChanged, isNull);
    expect(_checked(tester, _music), isFalse);
    expect(find.byKey(_changed), findsOneWidget);
    expect(_saveAction(tester), isNull);
  });

  testWidgets(
      'a failed latest lookup keeps recent choices visible but cannot save until retry',
      (tester) async {
    var calls = 0;
    final results = <TikTokSettingsSelection?>[];
    await tester.pumpWidget(_app(_launcher(
        (_) => TikTokPublishingSettingsSheet(
            directPostAvailable: true,
            initialSettings: const PlatformPublishSettings(
                tiktokPublishMode: TikTokPublishMode.directPost),
            recentOptions: _options(),
            loadOptions: () async {
              if (++calls == 1) throw StateError('fake failure');
              return _options();
            },
            isCurrent: () => true),
        onResult: results.add)));
    await _tap(tester, find.text('Open settings'));
    expect(find.byKey(_privacy), findsOneWidget);
    expect(find.text('โหลดตัวเลือก TikTok ล่าสุดไม่สำเร็จ กรุณาลองใหม่'),
        findsOneWidget);
    await _choosePrivacy(tester, 'เฉพาะฉัน');
    await _tap(tester, find.byKey(_music));
    expect(_saveAction(tester), isNull);

    await _tap(
        tester, find.byKey(const ValueKey('uploader-tiktok-options-retry')));
    expect(calls, 2);
    expect(_checked(tester, _music), isTrue);
    expect(_saveAction(tester), isNotNull);
    await _tap(tester, find.byKey(_save));
    expect(results.single!.settings.tiktokPrivacyLevel,
        TikTokPrivacyLevel.selfOnly);
  });

  testWidgets('a remembered draft opens in Direct with recent choices at once',
      (tester) async {
    final pending = Completer<TikTokPublishingOptionsResult>();
    var calls = 0;
    await tester.pumpWidget(_app(_launcher((_) => TikTokPublishingSettingsSheet(
        directPostAvailable: true,
        // Saved before every post went out public (owner decision
        // 2026-12-15); its confirmation belonged to the draft.
        initialSettings: const PlatformPublishSettings(
            tiktokPublishMode: TikTokPublishMode.inboxDraft,
            tiktokMusicUsageConfirmed: true),
        recentOptions: _options(),
        loadOptions: () {
          calls++;
          return pending.future;
        },
        isCurrent: () => true))));
    await _tap(tester, find.text('Open settings'));
    expect(find.byKey(_direct), findsNothing,
        reason: 'There is no draft to choose while Direct Post is open');
    expect(calls, 1);
    expect(find.byKey(_privacy), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(_checked(tester, _music), isFalse);
    pending.complete(_options());
    await tester.pumpAndSettle();
  });

  testWidgets('Direct closed by the latest lookup drops the recent choices',
      (tester) async {
    var closed = 0;
    final results = <TikTokSettingsSelection?>[];
    await tester.pumpWidget(_app(_launcher(
        (_) => TikTokPublishingSettingsSheet(
            directPostAvailable: true,
            initialSettings: const PlatformPublishSettings(
                tiktokPublishMode: TikTokPublishMode.directPost),
            recentOptions: _options(),
            loadOptions: () async => throw const ApiException('Could not load',
                statusCode: 403, code: tikTokDirectPostDisabledCode),
            onDirectPostUnavailable: () => closed++,
            isCurrent: () => true),
        onResult: results.add)));
    await _tap(tester, find.text('Open settings'));
    expect(closed, 1);
    expect(find.byKey(_privacy), findsNothing);
    expect(find.byKey(_direct), findsNothing);
    await _tap(tester, find.byKey(_save));
    expect(results.single!.settings.tiktokPublishMode,
        TikTokPublishMode.inboxDraft);
    expect(results.single!.options, isNull);
  });

  testWidgets('the changed-details notice is translated', (tester) async {
    final pending = Completer<TikTokPublishingOptionsResult>();
    await tester.pumpWidget(_app(
        _launcher((_) => TikTokPublishingSettingsSheet(
            directPostAvailable: true,
            initialSettings: const PlatformPublishSettings(
                tiktokPublishMode: TikTokPublishMode.directPost),
            recentOptions: _options(),
            loadOptions: () => pending.future,
            isCurrent: () => true)),
        locale: const Locale('en')));
    await _tap(tester, find.text('Open settings'));
    expect(
        find.text(
            'Wait for the latest TikTok account information before setting up Direct post.'),
        findsNothing,
        reason: 'A missing viewer choice is the more useful message first');
    pending.complete(_options(nickname: 'ร้านใหม่'));
    await tester.pumpAndSettle();
    expect(
        find.text('Your TikTok account details changed. Check your choices again.'),
        findsOneWidget);
    expect(find.text('ร้านใหม่'), findsOneWidget);
  });
}
