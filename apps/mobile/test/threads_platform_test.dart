import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/localization/postdee_text.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/features/platforms/account_set_picker.dart';
import 'package:postdee_mobile/features/platforms/connections_screen.dart';
import 'package:postdee_mobile/features/platforms/social_platform.dart';
import 'package:postdee_mobile/features/platforms/social_platform_logo.dart';
import 'package:postdee_mobile/features/uploader/channel_presets.dart';
import 'package:postdee_mobile/features/uploader/channel_trim.dart';
import 'package:postdee_mobile/features/uploader/platform_caption_fields.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_defaults_store.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_preflight.dart';
import 'package:postdee_mobile/features/uploader/platform_publish_settings.dart';
import 'package:postdee_mobile/features/uploader/publish_post_preview.dart';
import 'package:postdee_mobile/features/uploader/publish_review_screen.dart';
import 'package:postdee_mobile/features/uploader/publish_video_plan.dart';
import 'package:postdee_mobile/features/uploader/threads_settings_panel.dart';
import 'package:postdee_mobile/features/uploader/threads_topic.dart';
import 'package:postdee_mobile/features/uploader/video_duration_guide.dart';

const _threads = SocialPlatform.threads;
const _instagram = SocialPlatform.instagramReels;

Widget _app(Widget child, {String language = 'th'}) => MaterialApp(
      locale: Locale(language),
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

const _fourPlatforms = [
  'TIKTOK',
  'YOUTUBE_SHORTS',
  'INSTAGRAM_REELS',
  'FACEBOOK_REELS'
];

void main() {
  group('platform value', () {
    test('Threads is the fifth connectable destination', () {
      expect(_threads.apiValue, 'THREADS');
      expect(_threads.label, 'Threads');
      expect(_threads.shortLabel, 'Threads');
      expect(connectablePlatforms, hasLength(5));
      expect(connectablePlatforms.last, _threads);
      expect(captionPlatforms, contains(_threads));
      expect(channelPresetPlatforms, contains(_threads));
      expect(accountSetPickerPlatforms, contains(_threads));
      expect(VideoDurationGuide.platforms, contains(_threads));
    });

    testWidgets('the Threads logo is the bundled full-tile mark',
        (tester) async {
      await tester.pumpWidget(_app(const SocialPlatformLogo(platform: _threads)));
      final image = tester.widget<Image>(find.byType(Image));
      expect((image.image as AssetImage).assetName,
          'assets/images/platforms/threads.png');
    });

    test('Threads connect pages may start on Threads or Instagram', () {
      for (final url in [
        'https://www.threads.com/oauth/authorize',
        'https://threads.net/oauth/authorize',
        'https://www.instagram.com/accounts/login',
        'https://app.postproxy.dev/connect/abc',
      ]) {
        expect(isTrustedSocialConnectUrl(url, _threads), isTrue, reason: url);
      }
      expect(isTrustedSocialConnectUrl('https://threads.net.evil.com/', _threads),
          isFalse);
      expect(socialConnectSheetHeightFraction(_threads), 0.9);
    });
  });

  group('availability', () {
    test('a list without Threads marks it unavailable; an empty one does not',
        () {
      expect(threadsListedOut(_fourPlatforms), isTrue);
      expect(threadsListedOut([..._fourPlatforms, 'THREADS']), isFalse);
      expect(threadsListedOut(const []), isFalse);
      final four = [
        for (final platform in _fourPlatforms)
          SocialConnectionResult(platform: platform, connected: false),
      ];
      expect(listedConnectablePlatforms(four), isNot(contains(_threads)));
      expect(listedConnectablePlatforms(const []), connectablePlatforms);
      expect(
          accountSetPlatforms(SocialAccountSet(setNumber: 1, connections: four)),
          isNot(contains(_threads)));
    });
  });

  group('topic', () {
    test('cleans a topic the way Threads takes it', () {
      expect(cleanThreadsTopic('  #ร้าน.เสื้อ&ผ้า '), 'ร้านเสื้อผ้า');
      // Every leading '#' goes, as on the server, so '##two' is not sent
      // as '#two' and '##' is no topic rather than a refused one.
      expect(cleanThreadsTopic('##two'), 'two');
      expect(cleanThreadsTopic(' ### three '), 'three');
      expect(cleanThreadsTopic('# #spaced'), 'spaced');
      expect(cleanThreadsTopic('.#dot'), 'dot');
      expect(cleanThreadsTopic('in#side'), 'in#side');
      expect(cleanThreadsTopic('##'), '');
      expect(cleanThreadsTopic(' . & '), '');
      expect(cleanThreadsTopic('a' * 60).runes.length, threadsTopicMaxLength);
    });

    test('suggests the first hashtag of the caption', () {
      expect(threadsTopicSuggestion('ลดราคา #เสื้อผ้า #sale'), 'เสื้อผ้า');
      expect(threadsTopicSuggestion('Try #Fashion_Week, today'), 'Fashion_Week');
      expect(threadsTopicSuggestion('no tags here'), '');
    });
  });

  group('settings', () {
    const threadsOnly = {_threads};

    test('THREADS carries the first hashtag as topic once resolved', () {
      final json = const PlatformPublishSettings()
          .resolvedForCaption('ของใหม่ #ร้านเสื้อ #sale')
          .toApiJson(selectedPlatforms: threadsOnly);
      expect(json, {
        'THREADS': {'topicTag': 'ร้านเสื้อ'},
      });
    });

    test('an empty topic is left out', () {
      expect(
          const PlatformPublishSettings()
              .resolvedForCaption('no hashtag')
              .toApiJson(selectedPlatforms: threadsOnly),
          {'THREADS': <String, Object?>{}});
      expect(
          const PlatformPublishSettings(threadsTopicTag: '')
              .resolvedForCaption('#tag')
              .toApiJson(selectedPlatforms: threadsOnly),
          {'THREADS': <String, Object?>{}});
    });

    test('a typed topic wins and the Threads caption override is sent', () {
      const settings = PlatformPublishSettings(
        usePlatformCaptions: true,
        platformCaptions: {_threads: 'สั้นๆ #อื่น'},
        threadsTopicTag: 'แฟชั่น',
      );
      expect(
          settings
              .resolvedForCaption('#หลัก')
              .toApiJson(selectedPlatforms: threadsOnly),
          {
            'THREADS': {'caption': 'สั้นๆ #อื่น', 'topicTag': 'แฟชั่น'},
          });
      expect(settings.canSubmit(_threads), isTrue);
    });

    test('the topic follows the Threads caption when it has one', () {
      const settings = PlatformPublishSettings(
        usePlatformCaptions: true,
        platformCaptions: {_threads: 'เฉพาะ Threads #ของThreads'},
      );
      expect(settings.resolvedThreadsTopic('#หลัก'), 'ของThreads');
    });

    test('recovery resolves the topic from the caption like the send', () {
      expect(
          const PlatformPublishSettings().toRecoveryApiJson(
              selectedPlatforms: threadsOnly, caption: 'x #topic'),
          {
            'THREADS': {'topicTag': 'topic'},
          });
    });

    test('a typed topic survives the draft, an automatic one stays automatic',
        () {
      final typed = PlatformPublishSettings.fromDraftJson(
          const PlatformPublishSettings(threadsTopicTag: 'แฟชั่น')
              .toDraftJson());
      expect(typed.threadsTopicTag, 'แฟชั่น');
      final automaticJson = const PlatformPublishSettings().toDraftJson();
      expect(automaticJson.containsKey('threadsTopicTag'), isFalse);
      expect(PlatformPublishSettings.fromDraftJson(automaticJson).threadsTopicTag,
          isNull);
    });

    test('a channel preset keeps no Threads settings', () {
      final channels = channelPresetChannelsFor(
        platforms: {_threads},
        connectionIdFor: (_) => 'conn-threads',
        settings: const PlatformPublishSettings(threadsTopicTag: 'x'),
      );
      expect(channels.single.platform, 'THREADS');
      expect(channels.single.settings, isEmpty);
      final restored = PlatformPublishDefaults.fromJson(
          {'version': 1, 'platform': 'THREADS', 'values': <String, Object?>{}});
      expect(restored, isNotNull);
      expect(
          PlatformPublishDefaults.fromJson({
            'version': 1,
            'platform': 'THREADS',
            'values': {'topicTag': 'x'}
          }),
          isNull);
    });
  });

  group('limits', () {
    test('Threads captions stop at 500 characters', () {
      expect(
          validatePlatformPublishPreflight(
              selectedPlatforms: {_threads}, caption: 'a' * 500),
          isNull);
      expect(
          validatePlatformPublishPreflight(
                  selectedPlatforms: {_threads}, caption: 'a' * 501)
              ?.code,
          'THREADS_CAPTION_TOO_LONG');
    });

    test('Threads takes up to 5 minutes and trim to fit cuts to it', () {
      final rule = platformVideoDurationRule(_threads)!;
      expect(rule.maximumSeconds, 300);
      expect(rule.minimumSeconds, isNull);
      expect(
          validatePlatformVideoDuration(
              platform: _threads, durationSeconds: 300),
          isNull);
      expect(
          validatePlatformVideoDuration(
                  platform: _threads, durationSeconds: 301)
              ?.code,
          'THREADS_DURATION_INVALID');
      final range = automaticChannelTrimRange(
          sourceDurationSeconds: 420, rule: rule);
      expect(range.startSeconds, 0);
      expect(range.durationSeconds, lessThanOrEqualTo(300));
      expect(range.durationSeconds, greaterThan(299));
    });

    test('Threads checks its file as MP4 or MOV', () {
      const media = PublishMediaMetadata(
          durationSeconds: 30,
          width: 1080,
          height: 1920,
          sizeBytes: 1000,
          container: 'matroska,webm');
      expect(
          validatePlatformMediaPreflight(platform: _threads, media: media)
              ?.code,
          'THREADS_CONTAINER_INVALID');
      expect(
          validatePlatformMediaPreflight(
              platform: _threads,
              media: const PublishMediaMetadata(
                  durationSeconds: 30,
                  width: 1080,
                  height: 1920,
                  sizeBytes: 1000,
                  container: 'mov,mp4,m4a,3gp,3g2,mj2')),
          isNull);
    });

    test('Threads gets the same file as Instagram', () {
      for (final bitRate in [12000000, 40000000]) {
        final plan = planPublishVideos(
          source: PublishVideoSource(
            width: 1080,
            height: 1920,
            durationSeconds: 30,
            sizeBytes: bitRate * 30 ~/ 8,
            averageFrameRate: 30,
            realFrameRate: 30,
            videoCodec: 'h264',
            videoBitRate: bitRate,
            hasAudio: true,
            audioCodec: 'aac',
            audioSampleRate: 48000,
            audioChannels: 2,
            container: 'mov,mp4,m4a,3gp,3g2,mj2',
          ),
          platforms: {_instagram, _threads},
          mainMustBePrepared: false,
        );
        expect(plan.platformVariants[_threads],
            plan.platformVariants[_instagram],
            reason: '$bitRate');
      }
    });
  });

  group('composer widgets', () {
    testWidgets('the Threads caption field counts up to 500', (tester) async {
      await tester.pumpWidget(_app(PlatformCaptionFields(
        captions: {_threads: 'a' * 12},
        onChanged: (_, __) {},
        validationMessage: (_) => null,
        visiblePlatforms: const [_threads],
      )));
      expect(find.byKey(const ValueKey('uploader-caption-THREADS')),
          findsOneWidget);
      expect(find.text('Threads: 12 / 500 ตัวอักษร'), findsOneWidget);
    });

    testWidgets('the AI target grid shows all five channels', (tester) async {
      await tester.pumpWidget(_app(PlatformCaptionAiTargets(
          selectedPlatforms: const {_threads}, onChanged: (_) {})));
      for (final platform in captionPlatforms) {
        expect(find.byKey(ValueKey('ai-caption-target-${platform.apiValue}')),
            findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('the topic starts from the first hashtag and can be edited',
        (tester) async {
      final topics = <String>[];
      await tester.pumpWidget(_app(ThreadsSettingsPanel(
        caption: 'ใหม่ #ร้านเสื้อ. #sale',
        topicTag: null,
        onTopicChanged: topics.add,
      )));
      final field = find.byKey(const ValueKey('uploader-threads-topic'));
      expect(tester.widget<TextField>(field).controller!.text, 'ร้านเสื้อ');
      expect(find.textContaining('ใช้แฮชแท็กแรกของแคปชั่น'), findsOneWidget);
      await tester.enterText(field, '#แฟชั่น.&');
      await tester.pump();
      expect(topics.last, 'แฟชั่น');
      await tester.enterText(field, '');
      await tester.pump();
      expect(topics.last, '');
    });

    testWidgets('the topic panel is translated', (tester) async {
      await tester.pumpWidget(_app(
          ThreadsSettingsPanel(
              caption: '#x', topicTag: null, onTopicChanged: (_) {}),
          language: 'vi'));
      expect(find.text(translatePostDeeEnglish('vi', 'Threads topic')),
          findsOneWidget);
      expect(find.text('Chủ đề Threads'), findsOneWidget);
    });
  });

  testWidgets('the preview has a Threads tab with the caption and cover note',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: PublishPostPreviewPane(
      data: PublishPostPreviewData(channels: const [
        PublishPostPreviewChannel(
            platform: _instagram, caption: 'IG caption', displayName: 'ig'),
        PublishPostPreviewChannel(
            platform: _threads,
            caption: 'Threads caption text',
            displayName: 'threads_shop'),
      ], caption: 'shared'),
      video: const ColoredBox(color: Colors.black),
      hasStartedPlayback: false,
      isPlaying: false,
    ))));
    await tester.pumpAndSettle();
    final tab = find.byKey(const ValueKey('preview-platform-THREADS'));
    expect(tab, findsOneWidget);
    await tester.tap(tab);
    await tester.pumpAndSettle();
    expect(find.textContaining('Threads caption text'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  group('review', () {
    test('review says the topic and that Threads picks the cover', () {
      expect(
          publishReviewOutcomeFor(_threads,
              settings: const PlatformPublishSettings()
                  .resolvedForCaption('#ร้าน')),
          'หัวข้อ: #ร้าน');
      expect(
          publishReviewOutcomeFor(_threads,
              settings:
                  const PlatformPublishSettings().resolvedForCaption('none')),
          'ไม่มีหัวข้อ');
      expect(threadsCoverReviewNote, contains('Threads'));
    });

    test('review lines have English and Japanese copy', () {
      for (final english in [
        'Topic: #{topic}',
        'No topic',
        'Threads picks the cover from the video',
      ]) {
        expect(postDeeUiTranslations.containsKey(english), isTrue,
            reason: english);
        expect(translatePostDeeEnglish('ja', english), isNot(english));
      }
      expect(translatePostDeeEnglish('vi', 'Topic: #ร้าน'), 'Chủ đề: #ร้าน');
    });
  });
}
