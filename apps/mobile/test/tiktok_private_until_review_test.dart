import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/tiktok_publishing_settings_sheet.dart';

// Direct TikTok step 4 (2026-11-29): while TikTok has not approved PostDee's
// own TikTok app, publishing options offer only SELF_ONLY and the server adds
// `privateOnlyUntilReview: true`. The sheet then explains why above the
// audience menu; TikTok's own rules in the sheet stay as they are.

const _notice = ValueKey('uploader-tiktok-private-until-review');
const _privacy = ValueKey('uploader-tiktok-privacy');
const _music = ValueKey('uploader-tiktok-music-consent');
const _save = ValueKey('uploader-platform-settings-save');

const _thai = 'ระหว่างที่ TikTok ยังไม่อนุมัติ PostDee '
    'โพสต์จะเห็นได้เฉพาะคุณ '
    'และต้องตั้งบัญชี TikTok เป็นบัญชีส่วนตัวไว้ก่อน';
const _english = 'Until TikTok approves PostDee, posts are visible only to '
    'you, and your TikTok account must be set to private.';

Map<String, Object?> _optionsJson({Object? privateOnly}) => {
      'status': 'ok',
      'connectionId': 'tiktok-direct-1',
      'creatorInfoRevision': 'b' * 64,
      'creatorInfo': {
        'creatorAvatarUrl': '',
        'creatorUsername': 'mina',
        'creatorNickname': 'Mina',
        'privacyLevelOptions': ['SELF_ONLY'],
        'commentDisabled': false,
        'duetDisabled': true,
        'stitchDisabled': false,
        'maxVideoPostDurationSec': 600,
      },
      if (privateOnly != null) 'privateOnlyUntilReview': privateOnly,
    };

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
        child: child!),
    home: Scaffold(body: home),
  );
}

Widget _sheet(TikTokPublishingOptionsResult options,
        {TikTokPublishMode mode = TikTokPublishMode.directPost}) =>
    Builder(
        builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<TikTokSettingsSelection>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => TikTokPublishingSettingsSheet(
                    directPostAvailable: true,
                    initialSettings:
                        PlatformPublishSettings(tiktokPublishMode: mode),
                    connectionDisplayName: 'Mina',
                    loadOptions: () async => options,
                    isCurrent: () => true)),
            child: const Text('Open settings')));

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('Open settings'));
  await tester.pumpAndSettle();
}

void main() {
  group('publishing options', () {
    test('read privateOnlyUntilReview only when it is exactly true', () {
      expect(
          TikTokPublishingOptionsResult.fromJson(
                  _optionsJson(privateOnly: true))
              .privateOnlyUntilReview,
          isTrue);
      // Older servers, PostProxy accounts and audited apps do not send it.
      for (final value in [null, false, 'true', 1]) {
        expect(
            TikTokPublishingOptionsResult.fromJson(
                    _optionsJson(privateOnly: value))
                .privateOnlyUntilReview,
            isFalse,
            reason: '$value');
      }
      final parsed =
          TikTokPublishingOptionsResult.fromJson(_optionsJson(privateOnly: true));
      expect(parsed.creatorInfo.privacyLevelOptions,
          [TikTokPrivacyLevel.selfOnly]);
      expect(parsed.connectionId, 'tiktok-direct-1');
    });
  });

  for (final language in ['th', 'en', 'vi', 'tl', 'ja']) {
    testWidgets('$language: the sheet explains private-only posting',
        (tester) async {
      await tester.pumpWidget(_app(
          _sheet(TikTokPublishingOptionsResult.fromJson(
              _optionsJson(privateOnly: true))),
          locale: Locale(language)));
      await _open(tester);
      final expected = postDeeTextForLocale(language, _thai, _english);
      if (language != 'th' && language != 'en') {
        expect(expected, isNot(_english), reason: 'translated');
      }
      expect(find.byKey(_notice), findsOneWidget);
      expect(
          find.descendant(of: find.byKey(_notice), matching: find.text(expected)),
          findsOneWidget);
      // Above the audience menu.
      expect(tester.getTopLeft(find.byKey(_notice)).dy,
          lessThan(tester.getTopLeft(find.byKey(_privacy)).dy));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('TikTok\'s rules stay: no default audience, toggles off, music',
      (tester) async {
    await tester.pumpWidget(_app(_sheet(
        TikTokPublishingOptionsResult.fromJson(_optionsJson(privateOnly: true)))));
    await _open(tester);
    final menu = tester.widget<DropdownButtonFormField<TikTokPrivacyLevel>>(
        find.byKey(_privacy));
    expect(menu.initialValue, isNull);
    for (final name in ['comment', 'duet', 'stitch']) {
      final control = tester.widget<CheckboxListTile>(
          find.byKey(ValueKey('uploader-tiktok-allow-$name')));
      expect(control.value, isFalse, reason: name);
      // Duet is turned off on this account, so it is greyed out.
      expect(control.onChanged == null, name == 'duet', reason: name);
    }
    expect(find.byKey(_music), findsOneWidget);
    expect(find.byKey(const ValueKey('uploader-tiktok-commercial')),
        findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(_save)).onPressed, isNull);
  });

  for (final privateOnly in [null, false]) {
    testWidgets('no notice when the server does not say so ($privateOnly)',
        (tester) async {
      await tester.pumpWidget(_app(_sheet(TikTokPublishingOptionsResult.fromJson(
          _optionsJson(privateOnly: privateOnly)))));
      await _open(tester);
      expect(find.byKey(_privacy), findsOneWidget);
      expect(find.byKey(_notice), findsNothing);
      expect(find.text(_thai), findsNothing);
    });
  }

  testWidgets('the draft delivery shows no notice', (tester) async {
    await tester.pumpWidget(_app(_sheet(
        TikTokPublishingOptionsResult.fromJson(_optionsJson(privateOnly: true)),
        mode: TikTokPublishMode.inboxDraft)));
    await _open(tester);
    expect(find.byKey(_notice), findsNothing);
  });
}
