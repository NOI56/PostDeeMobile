import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/tiktok_publishing_settings_sheet.dart';

// Servers whose TikTok accounts post through TikTok's Business API send
// `directPostPublicOnly: true` and `inboxDraftCaptionIncluded: false` on the
// TikTok connection: Direct Post videos are always public, and an inbox draft
// carries only the video. Servers that do not send them keep today's sheet.

const _save = ValueKey('uploader-platform-settings-save');
const _cancel = ValueKey('uploader-platform-settings-cancel');
// The draft/Direct chooser was removed (owner decision 2026-12-15); these
// keys are only checked to be absent.
const _direct = ValueKey('uploader-tiktok-mode-direct');
const _inbox = ValueKey('uploader-tiktok-mode-inbox');
const _privacy = ValueKey('uploader-tiktok-privacy');
const _publicAudience = ValueKey('uploader-tiktok-privacy-public');
const _music = ValueKey('uploader-tiktok-music-consent');
const _musicLine = ValueKey('uploader-tiktok-music-line');
const _noCaption = ValueKey('uploader-tiktok-inbox-no-caption');

// The fixed options the API answers for these accounts.
TikTokPublishingOptionsResult _publicOnlyOptions({String nickname = 'ร้านของฉัน'}) =>
    TikTokPublishingOptionsResult(
      connectionId: 'local-tiktok',
      creatorInfoRevision: 'a' * 64,
      creatorInfo: TikTokCreatorInfo(
        creatorAvatarUrl: '',
        creatorUsername: nickname,
        creatorNickname: nickname,
        privacyLevelOptions: const [TikTokPrivacyLevel.publicToEveryone],
        commentDisabled: false,
        duetDisabled: false,
        stitchDisabled: false,
        maxVideoPostDurationSec: 600,
      ),
    );

Widget _app(Widget home, {Locale locale = const Locale('th'), double scale = 1}) {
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
        data: MediaQuery.of(context).copyWith(
            disableAnimations: true, textScaler: TextScaler.linear(scale)),
        child: child!),
    home: Scaffold(body: home),
  );
}

Widget _sheet({
  PlatformPublishSettings initialSettings = const PlatformPublishSettings(
      tiktokPublishMode: TikTokPublishMode.directPost),
  // While Direct Post is open the sheet always posts directly; the inbox
  // draft is only the way left while it is closed.
  bool directPostAvailable = true,
  bool publicOnly = true,
  bool captionIncluded = false,
  ValueChanged<TikTokSettingsSelection?>? onResult,
  TikTokPublishingOptionsResult? options,
}) =>
    Builder(
        builder: (context) => TextButton(
            onPressed: () async {
              final result =
                  await showModalBottomSheet<TikTokSettingsSelection>(
                      context: context,
                      isScrollControlled: true,
                      useSafeArea: true,
                      builder: (_) => TikTokPublishingSettingsSheet(
                          directPostAvailable: directPostAvailable,
                          directPostPublicOnly: publicOnly,
                          inboxDraftCaptionIncluded: captionIncluded,
                          initialSettings: initialSettings,
                          connectionDisplayName: 'ร้านของฉัน',
                          loadOptions: () async =>
                              options ?? _publicOnlyOptions(),
                          isCurrent: () => true));
              onResult?.call(result);
            },
            child: const Text('Open settings')));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _open(WidgetTester tester) => _tap(tester, find.text('Open settings'));

VoidCallback? _saveAction(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byKey(_save)).onPressed;

void main() {
  testWidgets(
      'Direct Post shows the audience as public only, confirms music with a line and saves at once',
      (tester) async {
    final results = <TikTokSettingsSelection?>[];
    await tester.pumpWidget(_app(_sheet(onResult: results.add)));
    await _open(tester);

    expect(find.byKey(_privacy), findsNothing,
        reason: 'There is no audience to choose');
    expect(find.byKey(_publicAudience), findsOneWidget);
    expect(find.text('ทุกคน'), findsOneWidget);
    expect(find.text('โพสต์ตรงไป TikTok จะเผยแพร่ให้ทุกคนเห็นเสมอ'),
        findsOneWidget);
    expect(find.byKey(_music), findsNothing);
    expect(find.byKey(_musicLine), findsOneWidget);
    expect(find.text('เมื่อโพสต์ ถือว่าคุณยอมรับเงื่อนไขการใช้เพลงของ TikTok'),
        findsOneWidget);
    expect(find.text('อ่านเงื่อนไขการใช้เพลง'), findsOneWidget);
    // Every interaction can be allowed; none starts allowed.
    for (final name in ['comment', 'duet', 'stitch']) {
      final control = tester.widget<CheckboxListTile>(
          find.byKey(ValueKey('uploader-tiktok-allow-$name')));
      expect(control.value, isFalse);
      expect(control.onChanged, isNotNull);
    }
    expect(_saveAction(tester), isNotNull);

    await _tap(tester, find.byKey(const ValueKey('uploader-tiktok-allow-comment')));
    await _tap(tester, find.byKey(const ValueKey('uploader-tiktok-allow-stitch')));
    await _tap(tester, find.byKey(const ValueKey('uploader-tiktok-aigc')));
    await _tap(tester, find.byKey(_save));

    final settings = results.single!.settings;
    expect(settings.tiktokPrivacyLevel, TikTokPrivacyLevel.publicToEveryone);
    expect(settings.tiktokMusicUsageConfirmed, isTrue);
    final json = settings
        .copyWith(tiktokVideoDurationSeconds: 42)
        .toApiJson(selectedPlatforms: {SocialPlatform.tiktok})['TIKTOK']!
        as Map<String, Object?>;
    expect(json, containsPair('publishMode', 'DIRECT_POST'));
    expect(json, containsPair('privacyLevel', 'PUBLIC_TO_EVERYONE'));
    expect(json, containsPair('disableComment', false));
    expect(json, containsPair('disableDuet', true));
    expect(json, containsPair('disableStitch', false));
    expect(json, containsPair('isAigc', true));
    expect(json, containsPair('musicUsageConfirmed', true));
  });

  testWidgets('a remembered private audience becomes public', (tester) async {
    final results = <TikTokSettingsSelection?>[];
    await tester.pumpWidget(_app(_sheet(
        initialSettings: const PlatformPublishSettings(
            tiktokPublishMode: TikTokPublishMode.directPost,
            tiktokPrivacyLevel: TikTokPrivacyLevel.selfOnly),
        onResult: results.add)));
    await _open(tester);
    await _tap(tester, find.byKey(_save));
    expect(results.single!.settings.tiktokPrivacyLevel,
        TikTokPrivacyLevel.publicToEveryone);
  });

  testWidgets('commercial content still needs its type and saves without a music tick',
      (tester) async {
    final results = <TikTokSettingsSelection?>[];
    await tester.pumpWidget(_app(_sheet(onResult: results.add)));
    await _open(tester);
    await _tap(tester, find.byKey(const ValueKey('uploader-tiktok-commercial')));
    expect(_saveAction(tester), isNull);
    await _tap(tester, find.byKey(const ValueKey('uploader-tiktok-own-brand')));
    expect(_saveAction(tester), isNotNull);
    await _tap(tester, find.byKey(_save));
    expect(results.single!.settings.tiktokBrandOrganicToggle, isTrue);
    expect(results.single!.settings.tiktokMusicUsageConfirmed, isTrue);
  });

  testWidgets('the inbox draft says the caption must be written in TikTok',
      (tester) async {
    final results = <TikTokSettingsSelection?>[];
    // The draft is the only way while Direct Post is closed: no chooser.
    await tester.pumpWidget(_app(_sheet(
        directPostAvailable: false,
        initialSettings: const PlatformPublishSettings(),
        onResult: results.add)));
    await _open(tester);
    expect(find.byKey(_inbox), findsNothing);
    expect(find.byKey(_direct), findsNothing);
    expect(find.byKey(_noCaption), findsOneWidget);
    expect(find.text('แคปชั่นจะไม่ถูกส่งไปกับร่างใน TikTok เขียนแคปชั่นในแอป TikTok ตอนโพสต์'),
        findsOneWidget);
    await _tap(tester, find.byKey(_save));
    expect(results.single!.settings.tiktokPublishMode,
        TikTokPublishMode.inboxDraft);
    expect(results.single!.options, isNull);

    // The same remembered draft opens as a Direct Post while it is open.
    await tester.pumpWidget(_app(_sheet(
        initialSettings: const PlatformPublishSettings(),
        onResult: results.add)));
    await _open(tester);
    expect(find.byKey(_noCaption), findsNothing,
        reason: 'A Direct Post carries the caption');
    await _tap(tester, find.byKey(_save));
    expect(results.last!.settings.tiktokPublishMode,
        TikTokPublishMode.directPost);
  });

  testWidgets('without the flags the sheet is unchanged', (tester) async {
    await tester.pumpWidget(_app(_sheet(
        publicOnly: false,
        captionIncluded: true,
        initialSettings: const PlatformPublishSettings())));
    await _open(tester);
    // Even with only public viewing offered, the member chooses the audience
    // and ticks the music confirmation, as today.
    expect(find.byKey(_privacy), findsOneWidget);
    expect(find.byKey(_publicAudience), findsNothing);
    expect(find.byKey(_music), findsOneWidget);
    expect(find.byKey(_musicLine), findsNothing);
    expect(_saveAction(tester), isNull);
    await _tap(tester, find.byKey(_cancel));

    // The draft, used while Direct Post is closed, keeps the caption.
    await tester.pumpWidget(_app(_sheet(
        directPostAvailable: false,
        publicOnly: false,
        captionIncluded: true,
        initialSettings: const PlatformPublishSettings())));
    await _open(tester);
    expect(find.text('ตั้งค่าต่อใน TikTok'), findsOneWidget);
    expect(find.byKey(_noCaption), findsNothing);
  });

  for (final (locale, audience, line, music, noCaption) in [
    (
      const Locale('en'),
      'Everyone',
      'Direct posts to TikTok are always public.',
      'By posting, you agree to TikTok’s Music Usage Confirmation.',
      'The caption is not sent with the TikTok draft. Write it in the TikTok app when you post.'
    ),
    (
      const Locale('vi'),
      'Mọi người',
      'Bài đăng trực tiếp lên TikTok luôn ở chế độ công khai.',
      'Khi đăng, bạn đồng ý với bản Xác nhận sử dụng nhạc của TikTok.',
      'Chú thích sẽ không được gửi kèm bản nháp TikTok. Hãy viết chú thích trong ứng dụng TikTok khi đăng.'
    ),
    (
      const Locale('tl'),
      'Lahat',
      'Laging pampubliko ang mga direktang post sa TikTok.',
      'Sa pag-post, sumasang-ayon ka sa Kumpirmasyon sa Paggamit ng Musika ng TikTok.',
      'Hindi kasama ang caption sa TikTok draft. Isulat ito sa TikTok app kapag nag-post ka.'
    ),
  ]) {
    testWidgets('the new lines are translated (${locale.languageCode})',
        (tester) async {
      // The draft's line shows while Direct Post is closed...
      await tester.pumpWidget(_app(
          _sheet(
              directPostAvailable: false,
              initialSettings: const PlatformPublishSettings()),
          locale: locale));
      await _open(tester);
      expect(find.text(noCaption), findsOneWidget);
      await _tap(tester, find.byKey(_cancel));
      // ...and the Direct Post lines while it is open.
      await tester.pumpWidget(_app(
          _sheet(initialSettings: const PlatformPublishSettings()),
          locale: locale));
      await _open(tester);
      expect(find.text(noCaption), findsNothing);
      expect(find.text(audience), findsOneWidget);
      expect(find.text(line), findsOneWidget);
      expect(find.text(music), findsOneWidget);
    });
  }

  testWidgets('fits a small phone with large Thai text', (tester) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(_app(_sheet(), scale: 2));
    await _open(tester);
    await tester.ensureVisible(find.byKey(_publicAudience));
    await tester.ensureVisible(find.byKey(_musicLine));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('the connection flags fail toward today\'s sheet', () {
    final proxy = SocialConnectionResult.fromJson({
      'platform': 'TIKTOK', 'connected': true, 'directPostEnabled': true,
      'directPostPublicOnly': true, 'inboxDraftCaptionIncluded': false,
    });
    expect(proxy.directPostPublicOnly, isTrue);
    expect(proxy.inboxDraftCaptionIncluded, isFalse);
    final legacy = SocialConnectionResult.fromJson(
        {'platform': 'TIKTOK', 'connected': true, 'directPostEnabled': true});
    expect(legacy.directPostPublicOnly, isFalse);
    expect(legacy.inboxDraftCaptionIncluded, isTrue);
    final odd = SocialConnectionResult.fromJson({
      'platform': 'TIKTOK', 'connected': true,
      'directPostPublicOnly': 'yes', 'inboxDraftCaptionIncluded': 0,
    });
    expect(odd.directPostPublicOnly, isFalse);
    expect(odd.inboxDraftCaptionIncluded, isTrue);
  });
}
