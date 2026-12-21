import 'dart:async';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/shared/postdee_line_breaks.dart';
import 'package:postdee_mobile/features/shared/postdee_time_zone_note.dart';
import 'package:postdee_mobile/features/web_composer/web_composer_file_drop.dart';
import 'package:postdee_mobile/features/web_composer/web_composer_screen.dart';

import 'support/line_break_expectations.dart';
import 'support/web_composer_fakes.dart';

/// Stands in for the browser window's drag and drop events.
class _FakeFileDrops {
  bool Function()? accepts;
  void Function(bool dragging)? onDragging;
  void Function(List<XFile> files)? onDrop;
  var cancels = 0;

  WebComposerFileDropSubscription call({
    required bool Function() accepts,
    required void Function(bool dragging) onDragging,
    required void Function(List<XFile> files) onDrop,
  }) {
    this.accepts = accepts;
    this.onDragging = onDragging;
    this.onDrop = onDrop;
    return _FakeSubscription(this);
  }

  Future<void> drag(WidgetTester tester, bool dragging) async {
    onDragging!(dragging && accepts!());
    await tester.pumpAndSettle();
  }

  /// What the browser listener does: drops count only while accepted.
  Future<void> drop(WidgetTester tester, List<XFile> files) async {
    onDragging!(false);
    if (accepts!()) onDrop!(files);
    await tester.pumpAndSettle();
  }
}

class _FakeSubscription implements WebComposerFileDropSubscription {
  _FakeSubscription(this.owner);
  final _FakeFileDrops owner;

  @override
  void cancel() => owner.cancels += 1;
}

void main() {
  late FakeWebComposerGateway gateway;
  late FakeWebVideoPicker picker;
  late _FakeFileDrops drops;
  var connectionsOpened = 0;
  void Function()? onConnections;

  setUp(() {
    gateway = FakeWebComposerGateway();
    picker = FakeWebVideoPicker();
    drops = _FakeFileDrops();
    connectionsOpened = 0;
    onConnections = null;
  });

  Future<void> pump(
    WidgetTester tester, {
    String language = 'en',
    Size size = const Size(1280, 2600),
    String? initialCaption,
    DateTime Function()? now,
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
        probeVideo: fakeProbe(),
        listenForFileDrops: drops.call,
        openConnections: (_) async {
          connectionsOpened += 1;
          onConnections?.call();
        },
        initialCaption: initialCaption,
        now: now ?? DateTime.now,
      ),
    )));
    await tester.pumpAndSettle();
  }

  String buttonLabel(WidgetTester tester) {
    final texts = tester.widgetList<Text>(
        find.descendant(of: submitButton(), matching: find.byType(Text)));
    return texts.map((text) => text.data ?? '').join();
  }

  List<String> missing(WidgetTester tester) {
    final lines = <String>[];
    for (var i = 0;; i++) {
      final finder = find.byKey(ValueKey('web-composer-missing-$i'));
      if (finder.evaluate().isEmpty) return lines;
      lines.add(tester.widget<Text>(finder).data!);
    }
  }

  group('dragging a video onto the page', () {
    testWidgets('the dashed box invites the drop and takes one video',
        (tester) async {
      await pump(tester);
      expect(find.text('Drag a video here or choose a file from your computer'),
          findsOneWidget);

      await drops.drag(tester, true);
      expect(find.text('Drop the video here'), findsOneWidget);

      await drops.drop(tester, [webVideo()]);
      expect(find.text('Drop the video here'), findsNothing);
      expect(find.text('clip.mp4'), findsOneWidget);
      expect(find.text('12.0 MB · 0:45'), findsOneWidget);
      expect(
          find.byKey(const ValueKey('web-composer-video-error')), findsNothing);

      // With a video chosen, a drag says the drop replaces it.
      await drops.drag(tester, true);
      expect(find.text('Drop to replace this video'), findsOneWidget);
      await drops.drop(
          tester, [webVideo(name: 'second.mov', mimeType: 'video/quicktime')]);
      expect(find.text('second.mov'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a non-video gets the picker message; two files are refused',
        (tester) async {
      await pump(tester);
      await drops
          .drop(tester, [webVideo(name: 'notes.webm', mimeType: 'video/webm')]);
      expect(
          findDisplayText(
              'Only MP4 or MOV files can be posted. Choose another file.'),
          findsOneWidget);
      expect(
          find.byKey(const ValueKey('web-composer-video-name')), findsNothing);

      await drops.drop(tester, [webVideo(), webVideo(name: 'b.mp4')]);
      expect(findDisplayText('Drop one video at a time.'), findsOneWidget);
      expect(
          find.byKey(const ValueKey('web-composer-video-name')), findsNothing);

      // Too large: the same limit as the file chooser.
      await drops.drop(tester, [webVideo(bytes: 600 * 1024 * 1024)]);
      expect(
          findDisplayText(
              'This file is larger than 500 MB. Choose a smaller file.'),
          findsOneWidget);
    });

    testWidgets('a drop is ignored while a sheet covers the page',
        (tester) async {
      await pump(tester, initialCaption: 'Hello');
      await tapKey(tester, 'web-composer-close');
      // The leave sheet is open over the page.
      expect(drops.accepts!(), isFalse);
      await drops.drop(tester, [webVideo()]);
      expect(
          find.byKey(const ValueKey('web-composer-video-name')), findsNothing);
    });

    testWidgets('the listener stops when the page closes', (tester) async {
      await pump(tester);
      await tapKey(tester, 'web-composer-close');
      expect(drops.cancels, 1);
    });

    testWidgets('Thai copy for the drop box', (tester) async {
      await pump(tester, language: 'th');
      expect(find.text(keepWordsTogether('ลากวิดีโอมาวาง หรือเลือกไฟล์จากคอม')),
          findsOneWidget);
      await drops.drag(tester, true);
      expect(find.text('วางวิดีโอที่นี่'), findsOneWidget);
    });
  });

  group('the post button', () {
    testWidgets('says how many channels it posts to', (tester) async {
      await pump(tester, initialCaption: 'Mango sticky rice');
      expect(buttonLabel(tester), 'Post');
      await pickWebVideo(tester, picker, webVideo());
      await toggleChannel(tester, 'INSTAGRAM_REELS');
      expect(buttonLabel(tester), 'Post to 1 channel');
      await toggleChannel(tester, 'FACEBOOK_REELS');
      expect(buttonLabel(tester), 'Post to 2 channels');
      await tapKey(tester, 'web-composer-schedule-later');
      expect(buttonLabel(tester), 'Schedule 2 posts');
      await toggleChannel(tester, 'FACEBOOK_REELS');
      expect(buttonLabel(tester), 'Schedule 1 post');
      expect(find.byType(FilledButton), findsOneWidget);
    });

    testWidgets('Thai labels', (tester) async {
      await pump(tester, language: 'th', initialCaption: 'ข้าวเหนียวมะม่วง');
      expect(buttonLabel(tester), 'โพสต์');
      await pickWebVideo(tester, picker, webVideo());
      await toggleChannel(tester, 'INSTAGRAM_REELS');
      await toggleChannel(tester, 'FACEBOOK_REELS');
      expect(buttonLabel(tester), 'โพสต์ไป 2 ช่องทาง');
      await tapKey(tester, 'web-composer-schedule-later');
      expect(buttonLabel(tester), 'ตั้งเวลาโพสต์ 2 ช่องทาง');
    });

    testWidgets('names everything still missing at once', (tester) async {
      await pump(tester);
      expect(submitEnabled(tester), isFalse);
      expect(missing(tester), [
        'Choose a video before posting.',
        'Choose at least one channel.',
        'Add a caption before posting.',
      ]);

      await pickWebVideo(tester, picker, webVideo());
      await toggleChannel(tester, 'TIKTOK');
      expect(missing(tester), [
        'Set up TikTok before posting.',
        'Add a caption before posting.',
      ]);

      await tester.enterText(
          find.byKey(const ValueKey('web-composer-caption')), 'Hello');
      await tester.pumpAndSettle();
      expect(missing(tester), ['Set up TikTok before posting.']);

      await saveTikTokDirectPost(tester);
      expect(submitEnabled(tester), isTrue);
      // Nothing missing: no line at all, and no "ready" line.
      expect(
          find.byKey(const ValueKey('web-composer-next-step')), findsNothing);
      expect(missing(tester), isEmpty);
    });

    testWidgets('Thai missing lines keep their wording', (tester) async {
      await pump(tester, language: 'th');
      expect(missing(tester), [
        keepWordsTogether('เลือกวิดีโอก่อนโพสต์'),
        keepWordsTogether('เลือกอย่างน้อย 1 ช่องทาง'),
        keepWordsTogether('เพิ่มแคปชั่นก่อนโพสต์'),
      ]);
    });

    for (final size in const [
      Size(1024, 768),
      Size(1280, 800),
      Size(1366, 768),
      Size(1440, 900),
    ]) {
      testWidgets('the missing lines fit at ${size.width.toInt()} px',
          (tester) async {
        await pump(tester, size: size);
        await drops.drag(tester, true);
        await tester.ensureVisible(submitButton());
        await tester.pumpAndSettle();
        expect(missing(tester), hasLength(3));
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('the posting time', () {
    testWidgets('names the time zone once, only while scheduling',
        (tester) async {
      final now = DateTime(2026, 12, 22, 10);
      await pump(tester, now: () => now);
      expect(
          find.byKey(const ValueKey('web-composer-time-zone')), findsNothing);

      await tapKey(tester, 'web-composer-schedule-later');
      final line = find.byKey(const ValueKey('web-composer-time-zone'));
      expect(line, findsOneWidget);
      expect(tester.widget<Text>(line).data,
          'Times in your time zone (${postDeeGmtOffsetLabel(now.timeZoneOffset)})');

      await tapKey(tester, 'web-composer-schedule-now');
      expect(line, findsNothing);
    });

    testWidgets('Thai time zone line', (tester) async {
      final now = DateTime(2026, 12, 22, 10);
      await pump(tester, language: 'th', now: () => now);
      await tapKey(tester, 'web-composer-schedule-later');
      expect(
          tester
              .widget<Text>(
                  find.byKey(const ValueKey('web-composer-time-zone')))
              .data,
          'เวลาตามเครื่องคุณ (${postDeeGmtOffsetLabel(now.timeZoneOffset)})');
    });
  });

  testWidgets('connecting a channel keeps the video, caption and channels',
      (tester) async {
    gateway.connections = [
      webConnection('INSTAGRAM_REELS'),
      webConnection('YOUTUBE_SHORTS', connected: false),
    ];
    await pump(tester);
    await pickWebVideo(tester, picker, webVideo());
    await tester.enterText(find.byKey(const ValueKey('web-composer-caption')),
        'Mango sticky rice');
    await toggleChannel(tester, 'INSTAGRAM_REELS');
    // The member connects YouTube on Connect channels, then comes back.
    onConnections = () => gateway.connections = [
          webConnection('INSTAGRAM_REELS'),
          webConnection('YOUTUBE_SHORTS'),
        ];

    await tapKey(tester, 'web-composer-connect-YOUTUBE_SHORTS');

    expect(connectionsOpened, 1);
    expect(find.byKey(const ValueKey('web-composer-screen')), findsOneWidget);
    expect(find.text('clip.mp4'), findsOneWidget);
    expect(find.text('Mango sticky rice'), findsOneWidget);
    expect(
        tester
            .widget<SwitchListTile>(find
                .byKey(const ValueKey('web-composer-channel-INSTAGRAM_REELS')))
            .value,
        isTrue);
    // The list was read again: YouTube can now be chosen.
    expect(find.byKey(const ValueKey('web-composer-connect-YOUTUBE_SHORTS')),
        findsNothing);
    expect(
        tester
            .widget<SwitchListTile>(find
                .byKey(const ValueKey('web-composer-channel-YOUTUBE_SHORTS')))
            .onChanged,
        isNotNull);
  });
}
