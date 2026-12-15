import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/tiktok_publishing_settings_sheet.dart';

// Every post goes out public (owner decision 2026-12-15): YouTube is public,
// Facebook publishes on the Page, and TikTok posts directly whenever the
// server offers Direct Post. Older choices from remembered settings, channel
// presets, restored drafts or "post again" become the public ones.

const _save = ValueKey('uploader-platform-settings-save');
const _direct = ValueKey('uploader-tiktok-mode-direct');
const _inbox = ValueKey('uploader-tiktok-mode-inbox');
const _privacy = ValueKey('uploader-tiktok-privacy');
const _revision =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

TikTokPublishingOptionsResult _options(List<TikTokPrivacyLevel> privacy) =>
    TikTokPublishingOptionsResult(
      connectionId: 'local-tiktok',
      creatorInfoRevision: _revision,
      creatorInfo: TikTokCreatorInfo(
        creatorAvatarUrl: '',
        creatorUsername: 'seller',
        creatorNickname: 'ร้านของฉัน',
        privacyLevelOptions: privacy,
        commentDisabled: false,
        duetDisabled: false,
        stitchDisabled: false,
        maxVideoPostDurationSec: 600,
      ),
    );

Widget _app(Widget home) {
  AppTheme.applyThemeMode(ThemeMode.light);
  return MaterialApp(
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
        child: child!),
    home: Scaffold(body: home),
  );
}

Widget _tikTokSheet({
  required bool directPostAvailable,
  bool publicOnly = false,
  List<TikTokPrivacyLevel> privacy = const [
    TikTokPrivacyLevel.publicToEveryone,
    TikTokPrivacyLevel.selfOnly,
  ],
  ValueChanged<TikTokSettingsSelection?>? onResult,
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
                          // A remembered draft from before 2026-12-15.
                          initialSettings: const PlatformPublishSettings(
                              tiktokPublishMode: TikTokPublishMode.inboxDraft),
                          connectionDisplayName: 'ร้านของฉัน',
                          loadOptions: () async => _options(privacy),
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

void main() {
  group('the settings of a new post', () {
    test('start public on YouTube', () {
      expect(const PlatformPublishSettings().youtubeVisibility,
          YouTubeVisibility.public);
    });

    test('turn older choices into public ones', () {
      const older = PlatformPublishSettings(
        tiktokPublishMode: TikTokPublishMode.inboxDraft,
        youtubeVisibility: YouTubeVisibility.private,
        facebookPublishMode: FacebookPublishMode.pageDraft,
        youtubeTitle: 'ร้านของฉัน',
        youtubeMadeForKids: false,
        youtubeContainsSyntheticMedia: false,
        facebookIsAiGenerated: true,
      );
      final public = older.withPublicPosting(tikTokDirectPost: true);
      expect(public.youtubeVisibility, YouTubeVisibility.public);
      expect(public.facebookPublishMode, FacebookPublishMode.publish);
      expect(public.tiktokPublishMode, TikTokPublishMode.directPost);
      // Answers the seller gave stay.
      expect(public.youtubeMadeForKids, isFalse);
      expect(public.facebookIsAiGenerated, isTrue);
      expect(
          public.toApiJson(selectedPlatforms: {
            SocialPlatform.youtubeShorts,
            SocialPlatform.facebookReels,
          }),
          allOf(
              containsPair(
                  'YOUTUBE_SHORTS', containsPair('visibility', 'public')),
              containsPair('FACEBOOK_REELS',
                  containsPair('publishMode', 'PUBLISH'))));
    });

    test('a Facebook Page with no choice yet publishes', () {
      final settings = const PlatformPublishSettings()
          .withPublicPosting(tikTokDirectPost: false);
      expect(settings.facebookPublishMode, FacebookPublishMode.publish);
      expect(settings.channelStepMessage(SocialPlatform.facebookReels), isNull);
      expect(settings.canSubmit(SocialPlatform.facebookReels), isTrue);
    });

    test('a TikTok draft stays while Direct Post is closed', () {
      const draft = PlatformPublishSettings(
          tiktokPublishMode: TikTokPublishMode.inboxDraft);
      expect(draft.withPublicPosting(tikTokDirectPost: false).tiktokPublishMode,
          TikTokPublishMode.inboxDraft);
    });

    test('moving to Direct Post drops agreements given for a draft', () {
      const draft = PlatformPublishSettings(
        tiktokPublishMode: TikTokPublishMode.inboxDraft,
        tiktokMusicUsageConfirmed: true,
        tiktokBrandedContentPolicyConfirmed: true,
        tiktokCreatorInfoRevision: _revision,
        tiktokVideoDurationSeconds: 12,
      );
      final direct = draft.withPublicPosting(tikTokDirectPost: true);
      expect(direct.tiktokMusicUsageConfirmed, isFalse);
      expect(direct.tiktokBrandedContentPolicyConfirmed, isFalse);
      expect(direct.tiktokCreatorInfoRevision, isNull);
      expect(direct.tiktokVideoDurationSeconds, isNull);
      // Direct Post needs who can view, so the channels step asks for it.
      expect(direct.channelStepMessage(SocialPlatform.tiktok), isNotNull);
    });

    test('the change check ignores the choices made public for the seller',
        () {
      const older = PlatformPublishSettings(
        tiktokPublishMode: TikTokPublishMode.inboxDraft,
        youtubeVisibility: YouTubeVisibility.private,
        facebookPublishMode: FacebookPublishMode.pageDraft,
      );
      final public = older.withPublicPosting(tikTokDirectPost: true);
      expect(older.toChangeCheckJson(), public.toChangeCheckJson());
      // A seller's own answer still counts as a change.
      expect(
          public
              .copyWith(youtubeMadeForKids: false)
              .toChangeCheckJson(),
          isNot(public.toChangeCheckJson()));
      // What is saved still holds what is stored.
      expect(older.toDraftJson()['youtubeVisibility'], 'private');
    });

    test('settings already public come back unchanged', () {
      const settings = PlatformPublishSettings(
        tiktokPublishMode: TikTokPublishMode.directPost,
        facebookPublishMode: FacebookPublishMode.publish,
      );
      expect(
          identical(settings.withPublicPosting(tikTokDirectPost: true),
              settings),
          isTrue);
    });
  });

  group('TikTok settings', () {
    testWidgets('post directly with no draft choice while Direct Post is open',
        (tester) async {
      final results = <TikTokSettingsSelection?>[];
      await tester.pumpWidget(_app(
          _tikTokSheet(directPostAvailable: true, onResult: results.add)));
      await _tap(tester, find.text('Open settings'));

      expect(find.byKey(_inbox), findsNothing);
      expect(find.byKey(_direct), findsNothing);
      expect(find.text('ส่งเป็นร่างเข้า TikTok'), findsNothing);
      // The free plan's own audience choice, with nothing chosen for it.
      expect(find.byKey(_privacy), findsOneWidget);
      expect(
          tester.widget<FilledButton>(find.byKey(_save)).onPressed, isNull);

      await _tap(tester, find.byKey(_privacy));
      await tester.tap(find.text('ทุกคน').last);
      await tester.pumpAndSettle();
      // TikTok's music agreement is part of the same settings (owner
      // decision 2026-12-16), so Save waits for it.
      expect(
          tester.widget<FilledButton>(find.byKey(_save)).onPressed, isNull);
      await _tap(tester,
          find.byKey(const ValueKey('uploader-tiktok-music-consent')));
      await _tap(tester, find.byKey(_save));

      final settings = results.single!.settings;
      expect(settings.tiktokPublishMode, TikTokPublishMode.directPost);
      expect(settings.tiktokPrivacyLevel, TikTokPrivacyLevel.publicToEveryone);
    });

    testWidgets('public-only accounts need no audience choice', (tester) async {
      final results = <TikTokSettingsSelection?>[];
      await tester.pumpWidget(_app(_tikTokSheet(
          directPostAvailable: true,
          publicOnly: true,
          privacy: const [TikTokPrivacyLevel.publicToEveryone],
          onResult: results.add)));
      await _tap(tester, find.text('Open settings'));

      expect(find.byKey(_inbox), findsNothing);
      expect(find.byKey(_privacy), findsNothing);
      expect(find.byKey(const ValueKey('uploader-tiktok-privacy-public')),
          findsOneWidget);
      await _tap(tester, find.byKey(_save));
      expect(results.single!.settings.tiktokPublishMode,
          TikTokPublishMode.directPost);
    });

    testWidgets('send a draft only while Direct Post is closed', (tester) async {
      final results = <TikTokSettingsSelection?>[];
      await tester.pumpWidget(_app(
          _tikTokSheet(directPostAvailable: false, onResult: results.add)));
      await _tap(tester, find.text('Open settings'));

      expect(find.byKey(_inbox), findsNothing);
      expect(find.byKey(_direct), findsNothing);
      expect(find.byKey(_privacy), findsNothing);
      expect(find.text('ตั้งค่าต่อใน TikTok'), findsOneWidget);
      await _tap(tester, find.byKey(_save));
      expect(results.single!.settings.tiktokPublishMode,
          TikTokPublishMode.inboxDraft);
    });
  });
}
